# Harness agents — Pi + agy

Shared role Markdown files define protocols; `SUBAGENTS.lrf` retains authority, effect gates, safety and handoff rules. `AGENT_ROUTER.md` is the selection manifest. A protocol file does not register a runtime agent.

## Registered Pi profiles

| Profile | Provider/model | Reasoning | Tools |
|---|---|---|---|
| `pi/worker-easy.md` | `openai-codex/gpt-6-luna` | low | read, bash, edit, write |
| `pi/worker-medium.md` | `openai-codex/gpt-6-luna` | medium | read, bash, edit, write |
| `pi/worker-hard.md` | `openai-codex/gpt-6.1-sol` | high | read, bash, edit, write |
| `pi/attacker-low.md` | `openai-codex/gpt-6-luna` | low | read only |
| `pi/attacker-medium.md` | `openai-codex/gpt-6.1-sol` | high | read only |

Use native Pi subagent with the exact profile. On a shell host without native delegation, use `../scripts/invoke-pi-worker.ps1` (Windows PowerShell) or `../scripts/invoke-pi-worker.sh` (POSIX), canonical `[SIGMA/1]` handoff and correlated terminal provider/model/thinkingLevel verification. No provider fallback, automatic upgrade or Main-only fallback while supported Pi CLI is available. CODE requires explicit difficulty, approved exact files and checks, one writer/file and parent diff review.

`worker.md` supplies the shared CODE contract. `worker-agy.md` and `../skills/agy-subagent-router/SKILL.md` supply the opt-in agy procedure: separate current-task request or BOOTSTRAP `agent.astra63-root-tools`, current model discovery, bounded permissions, no recursion. Standalone utilities are not alternative worker backends.

## Shared review protocols

`filereader.md`, `explorer.md`, `researcher.md`, `proposer.md`, `auditor.md`, `verifier.md`, `verifier-blackhat.md`, `refactorer.md`, `critic.md`, `blackhat.md`, `compressor.md`, `orchestrator.md` remain shared protocols. They are not independently registered Pi profiles here. Parent must establish actual runtime/profile/model availability before invoking them; otherwise report FAILED/INCOMPLETE and missing independent assessment, never invent a role result or security PASS.

Proposal review precedes approval; security design review precedes CODE; integrated security review precedes a distinct independent Verifier. `verifier-blackhat.md` requires blind final-target discovery and `DISCOVERY_COMPLETE` before Attacker report access, then audits both coverage and complete correlated reports. Workflow: `../etl/security-review.seq`; canonical safety: `SUBAGENTS.lrf`. Shared maximum three correction cycles is not reset by revisions or tier changes.

Astra escalation remains parent-only, one-shot and evidence-gated under `subagent.failure-escalation` / `subagent.attacker-routing`; no Pi Astra profile is installed, so unavailable runtime fails closed. Never bypass via direct model selection or agy failure. Only exact runtime-verified `gpt-6.3-astra` root depth0 has optional non-inheritable tool authorization under BOOTSTRAP `agent.astra63-root-tools`; this changes neither effect approvals nor route eligibility.

CSS is presentation-only. Select one individual persona, with fixed FileReader/Compressor/Orchestrator exceptions in the router; never compose with main or `SUBAGENTS.css`. Parent owns final verification, shared evaluation and task-memory FINISH.
