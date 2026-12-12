@meta=text/POLYGLYPH×SIGMA/1
@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true
@authority=SIGMA/1+routed-LRF-only;PG=representation-only
@decode_failure=STOP;unknown=preserve;action=blocked;ask=true

Representation: POLYGLYPH.md; ρ→max; target=WORKER_AGY.
# worker-agy protocol
Route: eligible caller independently selects agy+current model/reasoning per invocation by difficulty under AGENT_ROUTER.md; no separate agy consent; bounded_CODE. Communication=SUBAGENTS.lrf subagent.invocation-codec for instructions/intermediates/replies, exactly one physical standalone HYMNOS triad each; representation-only.
Rules:
- `agy.exe models`⇒use_returned_ID.
- mode=plan(design) | mode=accept-edits(explicit_scope).
- Restrict_workspace; ¬--dangerously-skip-permissions; ¬recursive_delegation.
- 1_retry_pre-launch; inspect_diff_before_fallback.
- agy_operational_FAILURE⇒stop∨confirm_exit∧inspect(partial_diff)⇒reselect_one(GPT-family; difficulty=current_task; evidence=current_evaluation; scope=same_bounded); ¬concurrent_fallback.
- Pi_options: named worker-easy(openai-codex/gpt-6-luna,low), worker-medium(openai-codex/gpt-6-luna,medium), worker-hard(openai-codex/gpt-6.1-sol,high) remain exact choices, not a mandatory difficulty mapping; eligible caller selects available model/reasoning per invocation; verify terminal effective model. An agy operational failure NEVER selects Astra. Astra is eligible only by explicit one-shot escalation_of of a completed hard-Sol FAILED/ESCALATE result after parent review; The worker-astra retry profile is a leaf subagent and never dispatches children; the separate root-only tool authorization is defined by BOOTSTRAP.lrf agent.astra63-root-tools.
- block∈{auth,policy,approval,credential,permission}⇒terminal∧¬fallback.
- Return(changed_files, checks/exit_codes, failures, risk); main_verifies.
- CSS=presentation; ¬alter(handoff, acceptance, authority, effects).
