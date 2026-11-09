import { tool } from "@opencode-ai/plugin"
import type { PluginInput, Hooks } from "@opencode-ai/plugin"
import { randomBytes, createHash } from "node:crypto"
import { lstat, realpath, readFile, rm } from "node:fs/promises"
import { spawn } from "node:child_process"
import path from "node:path"
import { fileURLToPath } from "node:url"
import { containsCredentialLikeContent } from "../tools/agy_worker.ts"
import type { ReviewDepth, ReviewIdentity } from "../tools/model_routing.ts"
import { ASTRA_MODEL, HARD_SOL_MODEL, assertAttackerEscalation, normalizeReviewRole, reviewIdentity, selectAttackerProfile, configuredAgentModel, modelMatches, parseWorkerStatus, samePathSet, selectWorkerProfile, uniqueCurrentAssistant } from "../tools/model_routing.ts"

const harness = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..")
const roles = Object.freeze(["explorer", "researcher", "proposer", "auditor", "verifier", "refactorer", "critic", "attacker", "blackhat", "compressor", "worker"])
const roleContract = (role: string) => normalizeReviewRole(role) === "attacker" ? "blackhat.md" : `${role}.md`
const delegators = new Set(["researcher", "proposer"])
const MAX_ACTIVE_DESCENDANTS = 20
const MAX_ROOT_CHILDREN = 20
// Preserve real file names on case-sensitive hosts; the review digest reads them.
const key = (value: string) => process.platform === "win32" ? path.resolve(value).toLowerCase() : path.resolve(value)
const inside = (root: string, target: string) => key(target) === key(root) || key(target).startsWith(key(root) + path.sep)
const messageID = () => `msg_${Date.now().toString(16).padStart(12, "0")}${randomBytes(7).toString("hex")}`
const safeError = (error: unknown, limit = 500) => {
  const message = String((error as any)?.message ?? error)
  return containsCredentialLikeContent(message) ? "operation failed; sensitive error details redacted" : message.slice(0, limit)
}

async function artifactDigest(scope: readonly string[]) {
  const hash = createHash("sha256")
  for (const file of [...scope].sort()) {
    const bytes = await readFile(file)
    hash.update(JSON.stringify([file, bytes.length])); hash.update(bytes)
  }
  return hash.digest("hex")
}
type Route = { profile: string; difficulty?: "easy" | "medium" | "hard"; requestedModel?: { providerID: string; modelID: string }; requestedEffort?: "low" | "medium" | "high"; escalationOf?: string; reviewDepth?: ReviewDepth; review?: ReviewIdentity; reviewApproved?: boolean }
type Job = { id: string; parent: string; parentMessageID: string; root: string; depth: number; role: string; profile: string; difficulty?: "easy" | "medium" | "hard"; requestedModel?: { providerID: string; modelID: string }; requestedEffort?: "low" | "medium" | "high"; actualModel?: { providerID: string; modelID: string }; routeStatus: "unrouted" | "pending" | "configured" | "matched" | "mismatch" | "unknown"; escalationOf?: string; escalationReservedBy?: string; reviewDepth?: ReviewDepth; review?: ReviewIdentity; reviewApproved?: boolean; artifactDigest?: string; resultStatus: "SUCCESS" | "FAILED" | "ESCALATE" | "UNKNOWN"; scope: readonly string[]; writes: readonly string[]; leases: string[]; session?: string; promptID: string; state: string; error?: string; result?: string; resultLoaded?: boolean; deadline: number; stopped: boolean; cancelRequested: boolean; pendingLaunch: boolean; abortConfirmed?: boolean }

// Domain state is synchronous. All reservations happen before control yields to IO.
class State {
  jobs = new Map<string, Job>()
  sessions = new Map<string, Job>()
  leases = new Map<string, string>()
  queues = new Map<string, Map<string, { task_id: string; state: string }>>()
  reserve(parent: string, role: string, scope: string[], writes: string[], id: string, promptID: string, now: number, timeout: number, parentMessageID = "", route?: Route) {
    role = normalizeReviewRole(role)
    const ancestor = this.sessions.get(parent)
    if ((ancestor?.profile === "worker-astra" || ancestor?.profile === "attacker-hard")) throw new Error("Astra subagents are leaf-only")
    if (ancestor && (ancestor.stopped || ancestor.cancelRequested || ancestor.depth >= 2 || !delegators.has(ancestor.role))) throw new Error("parent is not an eligible live delegator")
    if (!roles.includes(role)) throw new Error("role is outside explicit allowlist")
    if (writes.length && role !== "worker") throw new Error("only worker may own writes")
    if (ancestor && (writes.length || scope.some((p) => !ancestor.scope.includes(p)))) throw new Error("grandchild scope must be inherited read-only")
    if (role === "attacker") {
      if (writes.length || !scope.length || !route?.review) throw new Error("attacker requires a bounded read-only review route")
      const selected = selectAttackerProfile(route.reviewDepth, route.escalationOf)
      reviewIdentity(route.review.target, route.review.revision, route.review.lens)
      if (route.profile !== selected.agent || !modelMatches(route.requestedModel, selected) || route.requestedEffort !== selected.reasoningEffort) throw new Error("invalid attacker profile/model/effort route")
    }
    let escalationSource: Job | undefined
    if (route?.escalationOf) {
      escalationSource = this.jobs.get(route.escalationOf)
      if (role === "attacker") {
        if (route.profile !== "attacker-hard" || route.reviewDepth !== "hard" || !modelMatches(route.requestedModel, ASTRA_MODEL)) throw new Error("invalid Astra attacker route")
        assertAttackerEscalation(escalationSource, { parent, root: ancestor?.root ?? parent, depth: (ancestor?.depth ?? 0) + 1, scope, writes, review: route.review, approved: route.reviewApproved })
      } else if (role !== "worker" || route.profile !== "worker-astra" || !escalationSource || escalationSource.escalationReservedBy || escalationSource.error || escalationSource.parent !== parent || escalationSource.root !== (ancestor?.root ?? parent) || escalationSource.role !== "worker" || escalationSource.difficulty !== "hard" || escalationSource.profile !== "worker-hard" || !modelMatches(escalationSource.actualModel, HARD_SOL_MODEL) || escalationSource.routeStatus !== "matched" || !escalationSource.stopped || !escalationSource.resultLoaded || escalationSource.state !== "completed" || !["FAILED", "ESCALATE"].includes(escalationSource.resultStatus)) throw new Error("source result is not eligible for one-shot Astra escalation")
    }
    const active = [...this.jobs.values()].filter((j) => !j.stopped)
    if (active.length >= MAX_ACTIVE_DESCENDANTS || (!ancestor && active.filter((j) => j.depth === 1).length >= MAX_ROOT_CHILDREN)) throw new Error(`descendant capacity exhausted (max ${MAX_ACTIVE_DESCENDANTS} active descendants per Runtime; immediate rejection)`)
    for (const p of writes) if (this.leases.has(p)) throw new Error("overlapping file ownership")
    const j: Job = { id, parent, parentMessageID, root: ancestor?.root ?? parent, depth: (ancestor?.depth ?? 0) + 1, role, profile: route?.profile ?? role, difficulty: route?.difficulty, requestedModel: route?.requestedModel, requestedEffort: route?.requestedEffort, actualModel: undefined, routeStatus: route ? "pending" : "unrouted", resultStatus: "UNKNOWN", escalationOf: route?.escalationOf, reviewDepth: route?.reviewDepth, review: route?.review, reviewApproved: route?.reviewApproved, scope: Object.freeze([...scope]), writes: Object.freeze([...writes]), leases: [...writes], promptID, state: "reserved", deadline: now + timeout, stopped: false, cancelRequested: false, pendingLaunch: true }
    this.jobs.set(id, j)
    if (escalationSource) escalationSource.escalationReservedBy = id
    for (const p of writes) this.leases.set(p, id)
    return j
  }
  canonicalize(j: Job, scope: string[], writes: string[]) {
    for (const p of writes) if (this.leases.has(p) && this.leases.get(p) !== j.id) throw new Error("realpath alias overlaps another worker")
    const ancestor = this.sessions.get(j.parent)
    if (ancestor && scope.some((p) => !ancestor.scope.includes(p))) throw new Error("canonical scope escapes inherited scope")
    for (const p of j.leases) if (this.leases.get(p) === j.id) this.leases.delete(p)
    j.scope = Object.freeze(scope); j.writes = Object.freeze(writes); j.leases = [...writes]
    for (const p of writes) this.leases.set(p, j.id)
  }
  notify(j: Job) {
    const q = this.queues.get(j.parent) ?? new Map()
    q.set(j.id, { task_id: j.id, state: j.state }); this.queues.set(j.parent, q)
  }
  releaseEscalation(j: Job) {
    if (!j.escalationOf || j.role === "attacker") return
    const source = this.jobs.get(j.escalationOf)
    if (source?.escalationReservedBy === j.id) source.escalationReservedBy = undefined
  }
  stop(j: Job, state: string) {
    if (j.stopped) return
    j.state = state; j.stopped = true
    for (const p of j.leases) if (this.leases.get(p) === j.id) this.leases.delete(p)
    if (!j.session && !["blocked", "creating", "submitting"].includes(state)) this.releaseEscalation(j)
    this.notify(j)
  }
  observe(j: Job, info: any, parts: any[] = []) {
    if (j.resultLoaded || info?.sessionID !== j.session || info?.role !== "assistant" || info?.parentID !== j.promptID) return
    if (!info.time?.completed || (!info.error && info.finish !== "stop")) return
    if (typeof info.providerID === "string" && typeof info.modelID === "string") {
      j.actualModel = { providerID: info.providerID, modelID: info.modelID }
      j.routeStatus = j.requestedModel ? modelMatches(j.actualModel, j.requestedModel) ? "matched" : "mismatch" : "unrouted"
    } else if (j.requestedModel) j.routeStatus = "unknown"
    const fullText = parts.filter((p) => p.type === "text" && typeof p.text === "string").map((p) => p.text).join("\n")
    const text = fullText.slice(0, 64_000)
    if (parts.length) {
      if (containsCredentialLikeContent(fullText)) {
        j.result = "FAILED: protected returned evidence rejected"
        j.resultStatus = "UNKNOWN"
      } else {
        j.result = text
        j.resultStatus = (j.role === "worker" || j.role === "attacker" && fullText.length <= 64_000) ? parseWorkerStatus(fullText) : "UNKNOWN"
      }
    }
    if (info.error) j.error = "assigned prompt assistant returned an error"
    if (j.routeStatus === "mismatch" || j.routeStatus === "unknown") j.error = "effective model did not match the selected profile"
    if (!j.stopped) this.stop(j, info.error || j.routeStatus === "mismatch" || j.routeStatus === "unknown" ? "failed" : "completed")
  }
  descendants(session: string): Job[] {
    const direct = [...this.jobs.values()].filter((j) => j.parent === session)
    return direct.flatMap((j) => [...(j.session ? this.descendants(j.session) : []), j])
  }
}

function wrapper(text: string) {
  if (typeof text !== "string" || text.length > 20_000 || text.replace(/\r\n/g, "\n").includes("\r")) throw new Error("invalid exact SIGMA/1 envelope/ordered fields")
  const lines = text.split(/\r?\n/)
  if (lines[0] !== "[SIGMA/1]" || lines[1] !== "<∑>" || lines.at(-1) !== "</∑>" || ["[SIGMA/1]", "<∑>", "</∑>"].some((marker) => text.split(marker).length !== 2) || text.includes("[/SIGMA/1]")) throw new Error("invalid exact SIGMA/1 envelope/ordered fields")
  const body = lines.slice(2, -1)
  if (body.some((line) => /^(?:\[SIGMA\/1\]|SIGMA\/1(?::.*)?|∑\/1: POLYGLYPH|<\/?[∑Γ]>)$/.test(line))) throw new Error("extra or legacy handoff marker")
  const fields = ["Role", "Target", "Acceptance", "Scope", "Known facts"]
  const rows = body.filter((line) => /^(?:Role|Target|Acceptance|Scope|Known facts):/.test(line))
  if (rows.length !== fields.length || body[0] !== rows[0] || rows.some((row, i) => !row.startsWith(`${fields[i]}: `) || !row.slice(fields[i].length + 2).trim())) throw new Error("invalid or duplicate handoff fields")
}

async function canonical(root: string, value: string) {
  if (typeof value !== "string" || !value || /[\x00-\x1f*?]/.test(value) || value.replace(/^[a-z]:[\\/]/i, "").includes(":")) throw new Error("invalid file path")
  const absolute = path.resolve(root, value)
  if (!inside(root, absolute) || key(root) === key(absolute)) throw new Error("path escapes worktree or is a directory")
  let cursor = absolute, suffix: string[] = []
  while (true) {
    try {
      const info = await lstat(cursor)
      if (cursor === absolute && !info.isFile() && !info.isSymbolicLink()) throw new Error("non-file target")
      break
    } catch (e: any) {
      if (e.code !== "ENOENT") throw e
      suffix.unshift(path.basename(cursor)); const parent = path.dirname(cursor)
      if (parent === cursor) throw new Error("no existing path ancestor")
      cursor = parent
    }
  }
  const resolved = path.join(await realpath(cursor), ...suffix)
  if (!suffix.length && !(await lstat(resolved)).isFile()) throw new Error("realpath target is not a file")
  if (resolved.split(/[\\/]/).some((segment) => /(^\.env(?:\..*)?$|credential|secret|token|\.pem$|\.key$|^id_rsa|^id_ed25519|\.pfx$|\.p12$|\.kdbx$)/i.test(segment))) throw new Error("protected realpath scope")
  if (!inside(await realpath(root), resolved)) throw new Error("realpath escapes worktree")
  return key(resolved)
}

// Deliberately accept only the installed native shapes; unknown operations are denied.
function operationFiles(name: string, args: any): { files: string[]; write: boolean } {
  if (!args || typeof args !== "object" || Array.isArray(args)) throw new Error("malformed tool arguments")
  const exact = (required: string[], optional: string[] = []) => {
    if (required.some((p) => typeof args[p] !== "string") || Object.keys(args).some((p) => ![...required, ...optional].includes(p))) throw new Error("unrecognized/malformed operation")
    if (Object.hasOwn(args, "replaceAll") && typeof args.replaceAll !== "boolean" || ["offset", "limit"].some((p) => Object.hasOwn(args, p) && (!Number.isInteger(args[p]) || args[p] < 0)) || Object.hasOwn(args, "include") && typeof args.include !== "string") throw new Error("malformed optional arguments")
  }
  if (name === "read") { exact(["filePath"], ["offset", "limit"]); return { files: [args.filePath], write: false } }
  if (name === "grep") { exact(["pattern", "path"], ["include"]); return { files: [args.path], write: false } }
  if (name === "edit") { exact(["filePath", "oldString", "newString"], ["replaceAll"]); return { files: [args.filePath], write: true } }
  if (name === "write") { exact(["filePath", "content"]); return { files: [args.filePath], write: true } }
  if (name !== "apply_patch") throw new Error("managed sessions deny native task, process, external and unknown tools")
  exact(["patchText"])
  const lines = args.patchText.replaceAll("\r\n", "\n").trimEnd().split("\n")
  if (lines.shift() !== "*** Begin Patch" || lines.pop() !== "*** End Patch") throw new Error("malformed patch envelope")
  const files: string[] = []; let action = "", moved = false, body = false
  for (const line of lines) {
    const header = /^\*\*\* (Add|Update|Delete) File: (.+)$/.exec(line)
    if (header) { files.push(header[2]); action = header[1]; moved = false; body = false; continue }
    const move = /^\*\*\* Move to: (.+)$/.exec(line)
    if (move && action === "Update" && !moved && !body) { files.push(move[1]); moved = true; continue }
    if (!action || action === "Delete" || line.startsWith("***") && line !== "*** End of File") throw new Error("unrecognized patch operation")
    if (action === "Add" ? !line.startsWith("+") : !/^(?:@@(?: .*?)?|[ +\-].*|\*\*\* End of File)$/.test(line)) throw new Error("malformed patch body")
    body = true
  }
  if (!files.length) throw new Error("empty patch")
  return { files, write: true }
}

function envelope(response: any, operation: string, requireData = true) {
  if (!response || response.error || response.response?.ok === false) throw new Error(`${operation}: explicit HTTP error envelope`)
  if (requireData && response.data === undefined) throw new Error(`${operation}: missing response data`)
  return response.data
}

async function preflight(role: string) {
  const receipt = path.join("A:/TMP/opencode", `rts-${randomBytes(12).toString("hex")}.json`)
  const script = path.join(harness, "scripts/invoke-rule-preflight.ps1")
  const run = (verify = false) => new Promise<void>((resolve, reject) => {
    const command = verify ? `& '${script.replaceAll("'", "''")}' -VerifyReceipt '${receipt}'` : `& '${script.replaceAll("'", "''")}' -Task change -Tag @('code','subagent','worker') -OutFile '${receipt}'`
    const child = spawn("pwsh.exe", ["-NoProfile", "-NonInteractive", "-Command", command], { stdio: "ignore", windowsHide: true, shell: false })
    const timer = setTimeout(() => { child.kill(); reject(new Error("local preflight timeout")) }, 30_000)
    child.once("error", () => { clearTimeout(timer); reject(new Error("local preflight unavailable")) })
    child.once("exit", (code) => { clearTimeout(timer); code === 0 ? resolve() : reject(new Error("local preflight failed")) })
  })
  try {
    await run(); await run(true)
    const r = JSON.parse(await readFile(receipt, "utf8"))
    if (r.schema !== "lrf-preflight/v1" || r.status !== "PASS" || key(r.root) !== key(path.join(harness, "rules/BOOTSTRAP.lrf")) || !Array.isArray(r.files) || !r.files.length || !["code", "worker", "subagent"].every((tag) => r.tags.includes(tag))) throw new Error("invalid preflight receipt")
    for (const file of r.files) {
      if (!inside(harness, file.path) || !/^[a-f0-9]{64}$/i.test(file.sha256)) throw new Error("escaped/malformed receipt reference")
      const actual = createHash("sha256").update(await readFile(file.path)).digest("hex")
      if (actual !== file.sha256.toLowerCase()) throw new Error("stale receipt hash")
    }
    // Canonical bounded role reads follow hash verification, never guessed model selection.
    await readFile(path.join(harness, "agents", roleContract(role)), "utf8")
  } finally { await rm(receipt, { force: true }) }
}

class Runtime {
  state = new State()
  disposed = false
  registered = false
  reconciling = false
  pollCursor = 0
  rootAgents = new Map<string, string>()
  errors: string[] = []
  timer: ReturnType<typeof setInterval>
  pending = new Set<Promise<any>>()
  input: PluginInput
  root: string
  check: typeof preflight
  constructor(input: PluginInput, root: string, check = preflight, interval = 2000) {
    this.input = input; this.root = root; this.check = check
    this.timer = setInterval(() => this.background(this.reconcile()), interval); this.timer.unref()
  }
  background(p: Promise<any>) {
    this.pending.add(p)
    void p.catch((e) => { this.errors.push(safeError(e, 300)); this.errors = this.errors.slice(-20) }).finally(() => this.pending.delete(p))
  }
  async call(operation: string, options: any, requireData = true) {
    const controller = new AbortController()
    let timer: ReturnType<typeof setTimeout>
    try {
      const timeout = new Promise<never>((_, reject) => { timer = setTimeout(() => { controller.abort(); reject(new Error(`${operation}: transport timeout; acceptance ambiguous`)) }, 15_000) })
      const namespace = operation === "agents" ? this.input.client.app : this.input.client.session
      return await Promise.race([namespace[operation]({ ...options, query: { ...options.query, directory: this.root }, signal: controller.signal }).then((r: any) => envelope(r, operation, requireData)), timeout])
    } finally { clearTimeout(timer!) }
  }
  dispatch(args: any, context: any) {
    if (this.disposed) throw new Error("scheduler disposed")
    wrapper(args.handoff)
    if (containsCredentialLikeContent(args.handoff)) throw new Error("protected handoff text")
    if (args.timeout_ms !== undefined && (!Number.isInteger(args.timeout_ms) || args.timeout_ms < 1000 || args.timeout_ms > 900000)) throw new Error("invalid timeout")
    if (!Array.isArray(args.scope_files) || !Array.isArray(args.write_files) || args.scope_files.length > 40 || args.write_files.length > 40) throw new Error("invalid bounded scope")
    if (typeof context.messageID !== "string" || !context.messageID) throw new Error("parent tool-call message identity unavailable")
    const lexical = (values: string[]) => values.map((p) => {
      if (typeof p !== "string" || !p || !inside(this.root, path.resolve(this.root, p))) throw new Error("invalid scope")
      return key(path.resolve(this.root, p))
    })
    const scope = lexical(args.scope_files), writes = lexical(args.write_files)
    if (new Set(scope).size !== scope.length || new Set(writes).size !== writes.length || writes.some((p) => !scope.includes(p))) throw new Error("duplicate/uninherited write scope")
    const role = normalizeReviewRole(args.role)
    const hasReviewArgs = [args.review_depth, args.review_target, args.review_revision, args.review_lens, args.review_approved].some((v) => v !== undefined)
    let route: Route | undefined
    if (role === "worker") {
      if (hasReviewArgs) throw new Error("review fields are accepted only for attacker role")
      const selected = selectWorkerProfile(args.difficulty, args.escalation_of)
      route = { profile: selected.agent, difficulty: args.difficulty, requestedModel: { providerID: selected.providerID, modelID: selected.modelID }, requestedEffort: selected.reasoningEffort, escalationOf: args.escalation_of }
    } else if (role === "attacker") {
      if (args.difficulty !== undefined) throw new Error("difficulty is accepted only for CODE worker role")
      const depth = args.review_depth ?? "low"
      const selected = selectAttackerProfile(depth, args.escalation_of)
      if (!scope.length) throw new Error("attacker requires a nonempty bounded artifact scope")
      const review = reviewIdentity(args.review_target, args.review_revision, args.review_lens)
      if (depth !== "hard" && args.review_approved !== undefined) throw new Error("review_approved is only for explicit hard escalation")
      route = { profile: selected.agent, reviewDepth: depth, review, reviewApproved: args.review_approved, requestedModel: { providerID: selected.providerID, modelID: selected.modelID }, requestedEffort: selected.reasoningEffort, escalationOf: args.escalation_of }
    } else {
      if (hasReviewArgs) throw new Error("review fields are accepted only for attacker role")
      if (args.difficulty !== undefined || args.escalation_of !== undefined) throw new Error("difficulty/escalation are accepted only for CODE worker role")
    }
    const parentJob = this.state.sessions.get(context.sessionID)
    if (!parentJob && context.agent !== "orchestrator") throw new Error("only root orchestrator can initiate dispatch")
    const j = this.state.reserve(context.sessionID, role, scope, writes, `rts_${randomBytes(12).toString("hex")}`, messageID(), Date.now(), Math.min(Math.max(args.timeout_ms ?? 300_000, 1000), 900_000), context.messageID, route)
    this.background(this.launch(j, structuredClone(args)))
    return { ...this.view(j), wake_mode: "queued-next-natural-parent-turn" }
  }
  async parentModel(j: Job) {
    const messages = await this.call("messages", { path: { id: j.parent }, query: { limit: 100 } })
    const current = uniqueCurrentAssistant(messages, j.parentMessageID)
    if (!current) throw new Error("current parent assistant message/model identity is unavailable or ambiguous")
    if (modelMatches(current, ASTRA_MODEL)) throw new Error("Astra is not permitted as a parent/main dispatcher model")
    return current
  }
  async launch(j: Job, args: any) {
    try {
      await this.check(j.role)
      const parent = await this.call("get", { path: { id: j.parent } })
      if (parent.id !== j.parent || (!this.state.sessions.has(j.parent) && parent.parentID)) throw new Error("unknown parent worker/ancestry")
      if (this.state.sessions.has(j.parent)) {
        const p = this.state.sessions.get(j.parent)!
        if (parent.parentID !== p.parent || p.stopped || p.cancelRequested) throw new Error("SDK ancestry mismatch or stopped parent")
      }
      const agents = await this.call("agents", {})
      if (!Array.isArray(agents)) throw new Error("app.agents malformed data")
      const matchingAgents = agents.filter((a: any) => a.name === j.profile)
      if (matchingAgents.length !== 1 || matchingAgents[0].mode !== "subagent" || matchingAgents[0].disable) throw new Error("requested agent profile unavailable, ambiguous, or not a subagent")
      const agent = matchingAgents[0]
      if (j.requestedModel) {
        const configured = configuredAgentModel(agent)
        if (!configured || !modelMatches(configured, j.requestedModel)) throw new Error("selected profile configured model is missing or mismatched")
      }
      if (j.role === "attacker" && agent.reasoningEffort !== j.requestedEffort) throw new Error("selected attacker profile reasoning effort is missing or mismatched")
      const scope = await Promise.all(args.scope_files.map((p: string) => canonical(this.root, p)))
      const writes = await Promise.all(args.write_files.map((p: string) => canonical(this.root, p)))
      if (new Set(scope).size !== scope.length || new Set(writes).size !== writes.length) throw new Error("case/realpath aliases in scope")
      this.state.canonicalize(j, scope, writes)
      if (j.role === "attacker") {
        // Bind the actual file bytes as well as the parent's explicit revision label.
        j.artifactDigest = await artifactDigest(j.scope)
      }
      if (j.escalationOf) {
        const source = this.state.jobs.get(j.escalationOf)
        if (j.role === "attacker") {
          assertAttackerEscalation(source && { ...source, escalationReservedBy: source.escalationReservedBy === j.id ? undefined : source.escalationReservedBy }, { parent: j.parent, root: j.root, depth: j.depth, scope: j.scope, writes: j.writes, review: j.review, approved: j.reviewApproved })
          if (!source?.artifactDigest || source.artifactDigest !== j.artifactDigest) throw new Error("attacker artifact revision changed since Sol assessment")
        }
        if (!source || !samePathSet(j.scope, source.scope) || !samePathSet(j.writes, source.writes)) throw new Error("Astra escalation scope/write set must exactly match the source task")
      }
      await this.parentModel(j)
      if (j.requestedModel) j.routeStatus = "configured"
      if (j.cancelRequested || this.disposed) { this.state.stop(j, "cancelled"); return }
      j.state = "creating"
      const created = await this.call("create", { body: { parentID: j.parent, title: `RTS ${j.profile} ${j.id}` } })
      if (typeof created.id !== "string") throw new Error("session.create missing ID; acceptance ambiguous")
      j.session = created.id; this.state.sessions.set(created.id, j)
      const actual = await this.call("get", { path: { id: created.id } })
      if (actual.id !== created.id || actual.parentID !== j.parent) throw new Error("SDK child identity/parentID mismatch")
      if (j.cancelRequested || this.disposed) { await this.abortJob(j); return }
      // Re-verify immediately before dispatch, after SDK/filesystem awaits.
      await this.check(j.role)
      if (j.cancelRequested || this.disposed) { await this.abortJob(j); return }
      if (j.role === "attacker" && await artifactDigest(j.scope) !== j.artifactDigest) throw new Error("attacker artifact revision changed before submission")
      j.state = "submitting"
      await this.call("promptAsync", { path: { id: j.session }, body: { messageID: j.promptID, agent: j.profile, system: `Managed RTS depth ${j.depth}. Selected profile: ${j.profile}; requested model: ${j.requestedModel ? `${j.requestedModel.providerID}/${j.requestedModel.modelID}` : "host role default"}; requested reasoning effort: ${j.requestedEffort ?? "provider default"}; explicit escalation source: ${j.escalationOf ?? "none"}. Exact inherited file scope: ${JSON.stringify(j.scope)}. Write ownership: ${JSON.stringify(j.writes)}. Native task, process and external tools are denied. Only read-only researcher/proposer at depth 1 may dispatch inherited read-only grandchildren; worker-astra and attacker-hard are leaf-only. For attacker review, exact target/revision/lens: ${JSON.stringify(j.review ?? null)}; parent-approved same-scope escalation: ${j.reviewApproved === true}. Attacker-hard requires the nonempty explicit escalation source above; absent source means FAILED without analysis. Attacker ESCALATE is only for completed bounded reasoning insufficiency with the exact structured RTS_ESCALATION evidence from blackhat.md, never operational or authorization failure. Parent handles build/test. For worker or attacker role, first physical output line must be exactly one 'RTS_STATUS: SUCCESS|FAILED|ESCALATE', and the same marker must not appear again. Report evidence/failures; never infer effects from permissions.`, parts: [{ type: "text", text: args.handoff }] } }, false)
      if (j.state === "submitting" && !j.cancelRequested) j.state = "running"
    } catch (e: any) {
      j.error = safeError(e)
      if (j.requestedModel && !j.session && j.state !== "creating") j.routeStatus = "unavailable"
      if (j.stopped) this.state.notify(j)
      else if (["creating", "submitting"].includes(j.state) || j.session) { j.state = "blocked"; this.state.notify(j) }
      else this.state.stop(j, j.cancelRequested ? "cancelled" : "failed")
    } finally { j.pendingLaunch = false; if (j.cancelRequested && !j.stopped && j.session) await this.abortJob(j) }
  }
  async reconcile() {
    if (this.reconciling || this.disposed) return
    this.reconciling = true
    try {
      const candidates = [...this.state.jobs.values()].filter((j) => !j.stopped || !j.resultLoaded && j.session)
      const start = candidates.length ? this.pollCursor % candidates.length : 0
      const bounded = [...candidates.slice(start), ...candidates.slice(0, start)].slice(0, 12)
      this.pollCursor = start + bounded.length
      for (const j of bounded) {
        if (!j.stopped && Date.now() >= j.deadline) await this.cancel(j.id, j.parent)
        if (!j.session) continue
        // Poll bounded recent messages, not idle-as-success. Correlation survives reordered events.
        const messages = await this.call("messages", { path: { id: j.session }, query: { directory: this.root, limit: 100 } })
        if (!Array.isArray(messages)) throw new Error("session.messages malformed data")
        for (const m of messages) this.state.observe(j, m.info, m.parts)
        if (j.stopped && !j.resultLoaded) {
          const final = messages.find((m: any) => m.info.parentID === j.promptID && m.info.time?.completed && (m.info.finish === "stop" || m.info.error))
          if (final) {
            this.state.observe(j, final.info, final.parts)
            j.resultLoaded = true
          }
          else if (j.state === "cancelled") j.resultLoaded = true
        }
      }
    } finally { this.reconciling = false }
  }
  async event(event: any) {
    if (event.type === "server.instance.disposed") { await this.dispose(); return }
    if (event.type === "message.updated") {
      const info = event.properties?.info, j = this.state.sessions.get(info?.sessionID)
      if (j) { this.state.observe(j, info); if (j.stopped) this.background(this.reconcile()) }
    }
    const sid = event.properties?.sessionID, j = this.state.sessions.get(sid)
    if (!j || j.stopped) return
    if (event.type === "permission.updated") j.state = "waiting_permission"
    if (event.type === "permission.replied" && j.state === "waiting_permission") j.state = "running"
    if (event.type === "session.error") { j.state = "blocked"; j.error = "session error; await correlated message/confirmed stop"; this.state.notify(j) }
    if (event.type === "session.idle" || event.type === "session.status") this.background(this.reconcile())
  }
  async abortJob(j: Job) {
    if (j.stopped || j.pendingLaunch && !j.session) return
    if (!j.session) { j.state = "blocked"; j.error = "no confirmed session ID; reservation retained"; this.state.notify(j); return }
    j.state = "cancelling"
    try {
      const stopped = await this.call("abort", { path: { id: j.session } })
      if (stopped !== true) throw new Error("abort did not confirm stop")
      j.abortConfirmed = true
      const statuses = await this.call("status", {})
      if (statuses[j.session]?.type !== "idle") throw new Error("abort accepted but idle stop not confirmed")
      this.state.stop(j, "cancelled")
    } catch (e: any) { if (!j.stopped) j.state = "blocked"; j.error = safeError(e); this.state.notify(j) }
  }
  authorized(id: string, session: string) {
    const j = this.state.jobs.get(id)
    if (!j || !(j.parent === session || j.root === session)) throw new Error("task is not owned by caller")
    return j
  }
  async cancel(id: string, session: string) {
    const j = this.authorized(id, session)
    const jobs = [...(j.session ? this.state.descendants(j.session) : []), j]
    for (const item of jobs) item.cancelRequested = true
    for (const item of jobs) if (!item.pendingLaunch) await this.abortJob(item)
    return this.view(j)
  }
  view(j: Job) { return { task_id: j.id, session_id: j.session, parent_id: j.parent, depth: j.depth, role: j.role, profile: j.profile, difficulty: j.difficulty, review_depth: j.reviewDepth, review_target: j.review?.target, review_revision: j.review?.revision, review_lens: j.review?.lens, artifact_digest: j.artifactDigest, requested_model: j.requestedModel ? `${j.requestedModel.providerID}/${j.requestedModel.modelID}` : undefined, requested_reasoning_effort: j.requestedEffort, effective_model: j.actualModel ? `${j.actualModel.providerID}/${j.actualModel.modelID}` : undefined, route_status: j.routeStatus, result_status: j.resultStatus, escalation_of: j.escalationOf, escalation_reserved_by: j.escalationReservedBy, state: j.state, confirmed_stopped: j.stopped, error: j.error } }
  async before(input: any, args: any) {
    const j = this.state.sessions.get(input.sessionID)
    if (["orchestration_status", "orchestration_result", "orchestration_cancel"].includes(input.tool)) return
    if ((j?.profile === "worker-astra" || j?.profile === "attacker-hard") && input.tool === "orchestration_dispatch") throw new Error("Astra subagents cannot dispatch child subagents")
    if (input.tool === "orchestration_dispatch" && j && delegators.has(j.role) && j.depth < 2 && !j.stopped && !j.cancelRequested) return
    if (j) {
      if (j.stopped || j.cancelRequested || ["blocked", "cancelling"].includes(j.state)) throw new Error("managed session is stopped/blocked")
      const op = operationFiles(input.tool, args)
      for (const file of op.files) {
        const p = await canonical(this.root, file)
        if (!j.scope.includes(p) || op.write && (!j.writes.includes(p) || this.state.leases.get(p) !== j.id)) throw new Error("file outside immutable session scope/lease")
      }
      return
    }
    // Unrecognized child sessions (including native task) never get a write bypass.
    const actual = await this.call("get", { path: { id: input.sessionID } })
    if (actual.id !== input.sessionID || actual.parentID || this.rootAgents.get(input.sessionID) !== "orchestrator") throw new Error("unknown worker/root identity: fail closed")
    if (input.tool === "task") throw new Error("native task bypass denied; use RTS dispatch")
    if (this.state.leases.size && !["read", "glob", "grep", "list", "orchestration_dispatch", "edit", "write", "apply_patch"].includes(input.tool)) throw new Error("opaque root operation denied while worker leases are active")
    if (["edit", "write", "apply_patch"].includes(input.tool)) {
      if ([...this.state.jobs.values()].some((job) => job.pendingLaunch && job.writes.length)) throw new Error("root writes paused until canonical file reservations settle")
      const op = operationFiles(input.tool, args)
      for (const file of op.files) if (this.state.leases.has(await canonical(this.root, file))) throw new Error("root cannot write leased worker file")
    }
  }
  async dispose() {
    if (this.disposed) return
    this.disposed = true; clearInterval(this.timer)
    for (const j of this.state.jobs.values()) if (!j.stopped) j.cancelRequested = true
    await Promise.allSettled([...this.pending])
    for (const j of [...this.state.jobs.values()].sort((a, b) => b.depth - a.depth)) if (!j.stopped) await this.abortJob(j)
  }
  hooks(): Hooks {
    const encode = async (fn: () => any) => { try { return JSON.stringify(await fn()) } catch (e: any) { return JSON.stringify({ status: "FAILED", error: String(e.message) }) } }
    const id = { task_id: tool.schema.string() }
    return {
      tool: {
        orchestration_dispatch: tool({ description: "Reserve one bounded child task. CODE worker calls require difficulty; Worker Astra requires a verified failed hard-Sol CODE result. Attacker uses separate review_depth; hard requires an approved same-target/revision/lens completed Sol ESCALATE with reasoning-insufficiency evidence. Observe asynchronously; no automatic model upgrades or parent prompts.", args: { role: tool.schema.enum(roles as any), review_depth: tool.schema.enum(["low", "medium", "hard"]).optional(), review_target: tool.schema.string().optional(), review_revision: tool.schema.string().optional(), review_lens: tool.schema.string().optional(), review_approved: tool.schema.boolean().optional(), difficulty: tool.schema.enum(["easy", "medium", "hard"]).optional(), escalation_of: tool.schema.string().optional(), handoff: tool.schema.string(), scope_files: tool.schema.array(tool.schema.string()).max(40), write_files: tool.schema.array(tool.schema.string()).max(40).default([]), timeout_ms: tool.schema.number().int().min(1000).max(900000).default(300000) }, execute: async (args, context) => encode(() => this.dispatch(args, context)) }),
        orchestration_status: tool({ description: "Observe owned task state and deduplicated queued notifications (does not wait for completion).", args: { task_id: tool.schema.string().optional() }, execute: async (args, c) => encode(() => ({ tasks: args.task_id ? [this.view(this.authorized(args.task_id, c.sessionID))] : [...this.state.jobs.values()].filter((j) => j.parent === c.sessionID || j.root === c.sessionID).map((j) => this.view(j)), notifications: [...(this.state.queues.get(c.sessionID)?.values() ?? [])], observer_errors: this.errors })) }),
        orchestration_result: tool({ description: "Read correlated final result snapshot; pending is not successful evidence. Wait for every requested task before final synthesis.", args: id, execute: async (args, c) => encode(() => { const j = this.authorized(args.task_id, c.sessionID); this.background(this.reconcile()); return { ...this.view(j), evidence_ready: j.resultLoaded === true, result: j.stopped && j.resultLoaded ? j.result : undefined } }) }),
        orchestration_cancel: tool({ description: "Cancel task subtree; retain leases on abort/stop uncertainty.", args: id, execute: async (args, c) => encode(() => this.cancel(args.task_id, c.sessionID)) }),
      },
      event: async ({ event }) => this.event(event),
      "chat.message": async (input, output) => { const agent = input.agent ?? output.message.agent; if (agent) this.rootAgents.set(input.sessionID, agent) },
      "chat.params": async (input) => { this.rootAgents.set(input.sessionID, input.agent) },
      "tool.execute.before": async (input, output) => this.before(input, output.args),
      "experimental.chat.system.transform": async (input, output) => {
        if (!input.sessionID) return
        const q = this.state.queues.get(input.sessionID)
        if (q?.size) { output.system.push(`RTS queued notifications (check result tools; wait-all before synthesis): ${JSON.stringify([...q.values()])}`); q.clear() }
      },
      dispose: async () => this.dispose(),
    }
  }
}

const registrySymbol = Symbol.for("harness.rts.orchestrators.v1")
const registry: Map<string, Promise<Runtime>> = (globalThis as any)[registrySymbol] ??= new Map()
async function orchestration(input: PluginInput): Promise<Hooks> {
  const root = await realpath(input.worktree || input.directory)
  const identity = `${input.serverUrl.toString()}|${key(root)}`
  let promise = registry.get(identity)
  if (!promise) { promise = Promise.resolve(new Runtime(input, root)); registry.set(identity, promise) }
  const runtime = await promise
  if (runtime.registered) return {}
  runtime.registered = true
  return runtime.hooks()
}
// One plugin export only: auto-discovery must not interpret test helpers as plugins.
orchestration.testing = { State, Runtime, wrapper, canonical, operationFiles, envelope, registry, preflight, roleContract }
export default orchestration
