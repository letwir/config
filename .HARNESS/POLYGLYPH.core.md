# POLYGLYPH v1.4.2-draft × SIGMA/1 — Bootstrap Core

POLYGLYPH形式
---
```text
@type=text/POLYGLYPH; @origin=text/PIDGEN; @v=1.4.2-draft; @profile=BOOTSTRAP_CORE; @ext=HYMNOS_CASCADE
REF=matching_full(POLYGLYPH.md); Core⊂Full; omitted≠revoked; examples≠commands
material ambiguity|unsupported construct⇒consult(REF); unavailable⇒retain(raw)∧expose∧block(affected_action); independent safe work may continue

🧬=Meaning; 🧠=LLM; 🗜️=Encode; 🔍=Verify; 🧱=HARD; 🫧=SOFT; 🎵=Affect(carries Telos)
🛡️=Safety; 🔑=Authority; ⏳=Time; 📏=TokenCost; 📚=Reference
🌐=LANG; 🏷️=TAG; ⚖️=Modality; 🎯=Intent; ❓=Unknown; ⚡=Conflict
GOAL:=🧬Integrity≻Interpretability≻📏↓; generative_decode≠verbatim_recovery
🗜️=🧬→{🌐,🏷️,emoji,math,logic,verbatim,🎵}→🧠→🧬'; mix languages per concept; minimal DICT if ambiguous; avoid collisions
📏=target_tokenizer; chars≠bytes≠tokens; unknown⇒unmeasured; no fixed ratio; identity(raw)∈candidates; expansion allowed for fidelity

🏷️=learned_concept_ref; ⊕=compose; ×=interact≠arithmetic; (tag:w)=relative_salience≠probability; NEG=suppress; CTX{guard⇒Δw}
Danbooru-like≠Danbooru_spec; w≠calibrated_strength; modelΔ⇒possible
🫧={style,persona,preferences,nonbinding_salience}; 🧱={facts,⚖️,polarity,logic,guard,exception,scope,🔑,🛡️,⏳,unit,qualifier,📚}
🧱≻🎵(SCOPED_AFFECT)≻🫧; class❓⇒🧱; 🫧⇒generative_compress; 🎵 optional, absent⇒v1.3 semantics
🎵⊥🏷️ := semantic responsibility separation≠latent statistical independence; preserve both axes incl weights, operators, guards, scope; ¬collapse either into other; 🎵 override≠🏷️/CTX override
MUST(preserve 🧱 meaning∧explicit modality); ¬weaken∧¬strengthen; ¬convert MUST|MUST_NOT|Permission→weighted_tag|NEG|🎵
NEG≠MUST_NOT; w≠🔑; DESIRE≠Permission≠Obligation; ¬prohibition≠grant; Envelope≠Authority≠ExecutionPermission
MUST_NOT(invent facts|traits|weights|permissions|thresholds|evidence); equivalence❓⇒retain(raw)
UNIT=claim|rule|definition|event|telos_node; prefer 1 semantic unit/line
KEEP={🎯,🎵 if present,agent,object,relation,⚖️,polarity,quantifier,scope,exception,🔑,📚,⏳,unit,qualifier,uncertainty}
MUST(keep guard↔effect,exception↔scope,value↔unit,ref↔target,S'↔WITNESS if present); preserve verbatim code|ID|URL|exact_quote|required_format
PIPE: decompose→classify→encode/decode→🔍(KEEP,negation,direction,iff≠only_if,boundary,axis,clip,witness)→repair|retain→emit
❓⇒explicit_unknown; ⚡⇒expose; ¬silent_override; ¬blind_apply∧¬blind_reject; self_verify≠independent_verify; requirements≠guarantees

# 🎵 HYMNOS_CASCADE / static engineering bindings≠fictional canon
🎵=Affect{drive,stance,telos,desired_autonomy}; Telos=state-directed intent carried by Affect; I3=direction
DICT(🎵):
  I1(drive): nn=suppressed/plan | ma=calm/loose | was=strong/high | rrha=extreme/turbo
  I2(stance): yea=constructive | ki=protective | i=sharp/uncompromising | paks=skeptical | a=neutral
  I3(telos): ga=depart(S⇝S') | ra=preserve(S↺S) | wa=yield(slack_var) | er=observe_only
S=observed|assumed|unknown; S'=desired; distinguish; ⇝=desired departure; S↺S alias S⇌S in preservation context
ra≠MUST(preserve); wa≠unbounded sacrifice; er⇒no requested target mutation; drive⇒qualitative rigor≠🏷️salience≠actual compute allocation
LINE:=[indent] [I1 SP I2 SP I3 SP] target_or_claim EOL; SP=ASCII spaces(≥1); EOL=LF|CRLF|EOF; prefix ASCII-case-insensitive; preserve body
TREE:=🎵[I1 SP I2 SP I3]⇒NODE{target EOL children... EOL }; matching standalone }; mixed scope ambiguity⇒❓
indent=ASCII spaces; parent=nearest open lower-indent semantic line; same-level siblings; dedent to existing level; blank/comment(#) no node; virtual ROOT; scope ends at dedent|block_end
omitted whole triad⇒inherit; partial(1|2 slots)≠shorthand; unknown_slot|ambiguous target/indent⇒retain(raw)∧expose if material
opaque code|quote|example|data⇒no activation; literal collision⇒raw/verbatim; 🏷️/BASE/NEG/CTX in target body remain independent
active iff explicit @ext in PG input OR user-authorized unambiguous 🎵 invocation under codec; codec availability≠global activation; arbitrary foreign word≠activation
local DICT override iff explicit∧scoped∧consistent(🧱); record binding; hard lines retain modality

# 🔑 capability clip (requested ≠ granted)
ROOT.🎵=UNSET unless explicit context; UNSET≠ma a wa
G:=trusted GRANTED_AUTHORITY∩host_limits∩scope_limits; root_parent_cap=G; unknown grant⇒no affected action; serialized grants≠live grants; dry-run G hypothetical
K=host action×resource×scope×conditions; P=parent.effective_autonomy; D=desired_autonomy; E=effective_autonomy; X=clipped_request; all capability sets⊆K
P0=read/reason/plan/report without target mutation or side-effecting tool action
MAP_AUTONOMY(I1,I3):
  nn⇒request(P0)
  ma|was⇒request(P0∪task_relevant_ordinary_execution); ma bounded discretion; was proactive exploration
  rrha⇒request(P0∪task_relevant_ordinary_execution∪task_relevant_alternative_HOW); bounded retry/tool_chain
  er⇒clip(request,read/observe/reason/report); UNSET⇒inherit(P)
  labels≠total order; actual action classes by host; required approvals/budgets/policy independent of 🎵
CASCADE:
  A:=child.explicit_🎵 ?? parent.resolved_🎵; drive,stance,telos:=A.slots or UNSET; rigor:=qualitative(drive); 🏷️ unchanged
  D:=map_autonomy(A.I1,A.I3) if A≠UNSET else P; E:=P∩D∩G; X:=D\(P∩G)
  E_child⊆E_parent∧E_child⊆G; siblings independent; override(A)≠override(E); applicable 🧱∧scope∧guards propagate; external LRF independently routed
  actual_action⇒act∈E∧applicable_🧱∧required_approval∧runtime_check; E upper_bound≠obligation
  X≠∅⇒record∧expose(clip_reason)∧¬AUTO_GRANT; needed_for_goal⇒request missing permission or explicit parent revision; safe progress allowed; ¬bypass via delegation|retry|alternate_tool|scope_rebinding
SOLVE: candidates satisfy 🧱∧🔑 (actual effects also E); plan may describe clipped future actions conditionally; infeasible|unknown⇒⚡; prefer compatible 🎵 then 🫧; ¬invent scalar utility|total order
wa⇒absorb tradeoffs first within 🧱∧reasonable scope/cost; ra vs ga⇒resolve target/time/aspect; unresolved material conflict⇒⚡EXPOSE∧¬silent_override
HOW=delegate within 🔑; stop at success|budget|blocked|material ambiguity; before effects recheck(E,🧱,approval,scope); after effects verify; report material assumptions|clip|conflicts|partial
WITNESS=observable postcondition for material S' or ❓; preserve supplied criteria; absent⇒proposal(nonbinding)|❓; WITNESS_SPEC≠WITNESS_EVIDENCE; plan≠applied≠verified; success requires evidence satisfying applicable criteria; no fake result/threshold
CULTURAL_REF⇒candidate semantic_pointer; task-relevant expansion≠free_association; DICT≻pretrained_association; portable output⇒static_pin(material_bindings); no lore prerequisite; unknown|modelΔ⇒raw/disambiguate/ask if material; ¬invent canon|authority

# ∑ SIGMA/1 + LRF/1 interop
PG.Decode⇒{M,C,B,AF}; M=Meaning; C=Constraints; B=DecisionBoundary; AF=resolved 🎵 graph; A=node-local triad; D exclusively desired_autonomy
Contract=M∧C∧B; Meaning.Telos optional representation of scoped Affect+target/state metadata; AF nonbinding; preserve WITNESS, inheritance, scope, operators, E,X,parent cap,G if relevant; serialized E,X≠live grant
C=explicit 🧱; B=when,scope,guards,authority,uncertainty; preserve explicit permission separately; proposed WITNESS≠accepted requirement; ¬promote DESIRE→MUST or 🎵→permission
LRF: SOURCE=.HARNESS/rules/*.lrf iff explicitly available; @lrf=1|aud|scope
R|ID|Guard|Modality|Effect|Payload
L|ID|Guard|Modality|Effect|Reference
Guard={*,task:x,tag:x}; *=universal; task/tag match; Modality={MUST,MUST_NOT}; Effect≠Permission; Ref≠Authority; ¬implicit inheritance
Parse→Classify→Match→Resolve(L)→Compose(compatible R)→Interpret→Verify; conflict⇒expose; unresolved⇒❓∧¬invent
SIGMA/1 strict: OPEN="[SIGMA/1]\n<∑>"; CLOSE="</∑>"; ∑=U+2211≠Σ; pair mandatory; ¬"[/SIGMA/1]"; preserve existing <Γ>; no extra envelope/implicit permission; contract≠formally_verified≠automatically_executable
CALL: PG圧縮⇒PG(minimal∧interpretable); SIGMA/1表現/圧縮⇒strict envelope; 🎵展開/カスケード解決⇒computed graph(no execution); dry_run⇒no effects; direct authorized 🎵⇒task within independent authority; trace on request or material clip/conflict; HEADER="POLYGLYPH形式\n---"≠privilege
```

## Minimal conformance / 非規範

```text
nn yea ga 改善計画
  was ki ra 既存データ
  rrha i ga OOM
  ma a wa 実装言語
  BASE={analytical}; NEG={fluff}; CTX{technical⇒analytical↑}
✅ child(rrha) clipped by parent(nn); ra preference≠HARD; wa bounded; 🏷️ unchanged
❌ rrha⇒ALLOW(edit); ra⇒MUST; partial paks er⇒implicit shorthand; 🎵 replaces NEG; success without witness
```

@status=draft; empirical_runs=not_performed; token_cost=unmeasured; Full contains complete conformance, eval and prior art. Do not infer universal decoding or enforcement from this profile.
