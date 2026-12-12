@meta=text/POLYGLYPH×SIGMA/1
@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true
@authority=SIGMA/1+routed-LRF-only;PG=representation-only
@decode_failure=STOP;unknown=preserve;action=blocked;ask=true

Representation: POLYGLYPH.md v1.4.2-draft; selection manifest≠permission.
# Agent Router — Pi + agy
Authority: rules/BOOTSTRAP.lrf + matching rules/MANUAL.lrf + agents/SUBAGENTS.lrf (LOAD.lrf load.subagents/load.subagents.worker). References do not activate unmatched guards. Missing profile/runtime/model⇒FAILED, never inferred dispatch.

## Eligible CODE routes
- worker-easy: agents/pi/worker-easy.md; openai-codex/gpt-6-luna; low; shared worker.md.
- worker-medium: agents/pi/worker-medium.md; openai-codex/gpt-6-luna; medium; shared worker.md.
- worker-hard: agents/pi/worker-hard.md; openai-codex/gpt-6.1-sol; high; shared worker.md.
- worker-agy: worker.md + worker-agy.md + skills/agy-subagent-router/SKILL.md; eligible caller selection per invocation, no separate agy consent; current agy.exe models discovery; non-recursive, exact approved scope, plan/accept-edits only as authorized.
Pi native subagent(agent=exact-profile), or scripts/invoke-pi-worker.ps1 (windows-pwsh)/scripts/invoke-pi-worker.sh (POSIX) if native delegation unavailable; external profile=agents/pi/<profile>.md; canonical communication=SUBAGENTS.lrf subagent.invocation-codec for all instructions/intermediates/replies, one physical standalone HYMNOS triad each; parent verifies correlated terminal provider/model/thinkingLevel. No Main-only fallback while supported Pi CLI available. No provider/model fallback or automatic upgrade. One writer/file, one active backend/workstream; parent inspects actual result/diff before verification.

## Read-only review routes
- Attacker low: agents/pi/attacker-low.md; openai-codex/gpt-6-luna; low.
- Attacker medium: agents/pi/attacker-medium.md; openai-codex/gpt-6.1-sol; high.
Both use blackhat.md; Pi native or same Pi CLI with tools=read only. Canonical eligibility/evidence/one-shot restrictions: SUBAGENTS.lrf subagent.attacker-routing; reproduction: subagent.attacker-verification. Never infer an executable tier from conceptual ranking.
- FileReader: filereader.md; ordinary exact path/line lookup; Luna/Terra; fixed FILEREADER.css; bounded tuple-only output per subagent.filereader.
- Explorer: explorer.md; bounded upfront issue/dependency/boundary inventory; Luna/Terra; broad high-recall only stuck/sparse/repetitive.
- Researcher: researcher.md; scoped methods/docs/usage/side-effects or annotated CVE triage; Terra/Sol.
- Proposer: proposer.md; material planning uncertainty; Luna/Sol.
- Auditor: auditor.md; independent substantial-plan challenge; Terra/Sol.
- Verifier: verifier.md; independent final evidence check; Terra high routine/Sol xhigh high-risk or repeated failure.
- Verifier-blackhat: verifier-blackhat.md; independent final integrated target blind discovery BEFORE Attacker reports; then audit BOTH coverage+complete correlated reports; DISCOVERY_COMPLETE identity checkpoint; canonical subagent.verifier-blackhat/security-review-etl.
- Refactorer: refactorer.md; surgical defect diagnosis/repair proposal only, not implementation.
- Critic: critic.md; disputed-decision challenge; Terra/Sol.
- Compressor: compressor.md; settled task-specific handoff compression, not execution; Sol high; fixed COMPRESSOR.css.
- Orchestrator: orchestrator.md; ETL coordination+compressed delegation if actual runtime supports; Luna high; fixed ORCHESTRATOR.css.
Role Markdown is a protocol, not a registered Pi profile. Other than the five agents/pi profiles above, availability requires actual runtime registration/model evidence; absent⇒FAILED/INCOMPLETE with missing independent assessment, never claim a role ran. Independent reviewers remain distinct from CODE author/Attacker; missing role does not permit weaker security PASS.

## Retained escalation gates (not currently executable profiles)
worker-astra only explicit parent-approved one-shot same-scope retry of a completed correlated runtime-verified hard-Sol exact FAILED/ESCALATE after parent result+partial-diff review. attacker-hard only reviewed complete actual Sol attacker-medium exact ESCALATE reasoning_insufficiency under subagent.attacker-routing, same parent/root/target/revision/lens/scope and correlated source ID, blocked_by=[], nonempty unresolved reasoning, explicit parent approval+one-shot record. Astra children leaf-only; no automatic selection, agy fallback, or coverage upgrade. No such Pi profile is installed; missing runtime⇒FAILED, never select direct Astra. Root eligibility/tool exception stays BOOTSTRAP agent.mode/agent.astra63-root-tools (exact runtime-verified gpt-6.3-astra depth0 only, optional and non-inheritable).

## Shared gates
Canonical enforceable rules remain SUBAGENTS.lrf: subagent.invocation-codec/etl-context (exact handoff), subagent.preflight (fresh hashes+bounded reads), subagent.orchestrate (wait-all/lenses/160-descendant/depth2/shared3-cycle caps), subagent.etl-plan/implement/verify, subagent.security-review-etl/attacker-attempt-report/attacker-verification. Preserve proposal-before-approval, security-design-before-CODE, integrated-security-before-distinct-Verifier gates; material revisions invalidate affected reviews. Current-task approval remains necessary for effects; runtime availability never grants permission. No auth/policy/approval/credential/permission fallback.
CSS=one individual persona by stance/difficulty, never main/SUBAGENTS.css composition, presentation-only. Other selection cues: AUDITOR.css, BLACKHAT.css, CRITIC.css, EXPLORER.css, PROPOSER.css, REFACTORER.css, RESEARCHER.css, VERIFIER.css, WORKER.css. Fixed Orchestrator file spelling=orchestrator.css (case-insensitive Windows; use actual filename on POSIX). Model-context JSON is dated nonnormative evidence, not authority. Each eligible caller independently chooses Pi OR agy + available model/reasoning by invocation difficulty; no mandatory difficulty mapping. Named profiles retain their exact concrete bindings as options. Native Pi may select another currently available non-Astra model/reasoning with runtime verification; the CLI wrappers expose the concrete named options and never silently substitute. Standalone llama2coder is an independent utility, not a worker backend.
