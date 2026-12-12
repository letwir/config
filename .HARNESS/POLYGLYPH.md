# POLYGLYPH v1.4.2-draft × SIGMA/1

> Base: v1.3-draft (2026-12-08); merge: GPT v1.4 + Neon v1.4 + Danbooru preservation patch (2026-12-12).
> @rev=1.4.2-draft; HYMNOS_CASCADE remains optional; normative bindings below, not fictional canon.
> v1.3 input remains valid without 🎵; no automatic activation or authority change.
> Profile: Normative Full Spec. Δ1.4.2: symbol/terminology disambiguation + derived Bootstrap Core.
> Runtime profile: `POLYGLYPH.core.md`; core≠replacement for normative spec. If material semantics are missing or conflicting, consult matching full spec; unavailable⇒preserve(raw), expose uncertainty, block affected action.

POLYGLYPH形式
---
```text
@type=text/POLYGLYPH; @origin=text/PIDGEN; @v=1.4.2-draft; @ext=HYMNOS_CASCADE

🧬=Meaning; 🧠=LLM; 🗜️=Encode; 🔍=Verify; 🧱=HARD; 🫧=SOFT
🛡️=Safety; 🔑=Authority; ⏳=Time; 📏=TokenCost; 📚=Reference
🌐=LANG; 🏷️=TAG; ⚖️=Modality; 🎯=Intent; ❓=Unknown; ⚡=Conflict; 🎵=Affect(carries Telos)

GOAL:=🧬Integrity≻Interpretability≻📏↓
MODE:=GenerativeInterpretation≠LosslessReconstruction
🗜️=🧬→{🌐,🏷️,emoji,math,logic,verbatim,🎵}→🧠→🧬'
🌐=mix(🇬🇧∪🇯🇵∪🇨🇳∪🇪🇸∪…); ∀concept: choose precise, low-cost expression
emoji⇒semantic_ref|operator; context+🌐⇒meaning
MUST_NOT(use ambiguous symbol without disambiguation if meaning depends on it)
DICT:=implicit if unambiguous; else local minimal binding; avoid collisions
CULTURAL_REF⇒candidate(dynamic_link); portable_encoding⇒static_pin(material_bindings)
📏:=target_tokenizer; unknown⇒unmeasured; chars≠bytes≠tokens
NoFixedRatio; identity(raw)∈candidates; expansion=ALLOW if fidelity requires

🏷️=learned_concept_ref; ⊕=compose; ×=interact≠arithmetic
(tag:w)=relative_salience≠probability; NEG=suppress; CTX{guard⇒Δw}
Danbooru-like≠Danbooru_spec; w≠calibrated_strength; modelΔ⇒possible
🫧={style,persona,preferences,nonbinding_salience}
🧱={facts,⚖️,polarity,logic,guard,exception,scope,🔑,🛡️,⏳,unit,qualifier,📚}
🧱≻🎵≻🫧; class❓⇒🧱; 🫧⇒generative_compress
🎵=Affect{drive,stance,telos,desired_autonomy}; qualitative scoped preference; optional; absent⇒v1.3 semantics
Telos=state-directed intent carried by Affect; I3(telos)=its direction; SIGMA/1.Telos=optional representation of that scoped Affect and its target/state metadata
🎵⊥🏷️ := separate semantic responsibilities; ≠statistical independence; ≠latent-space guarantee
🏷️={concept_ref,⊕,×,(tag:w),↑↓,NEG,CTX}; 🎵={drive,stance,telos,slack,desired_autonomy}
MUST(preserve semantic operators, supplied weights, guards and scope of both axes)
MUST_NOT(collapse(🏷️→🎵) ∨ collapse(🎵→weighted_tag|NEG))
🎵 cascade≠🏷️/CTX cascade; affect override≠tag weight override
🎵≠🔑; 🎵≠ExecutionPermission; DESIRE≠Permission; Permission≠Obligation
MUST(preserve 🧱 meaning ∧ explicit modality)
MUST_NOT(weaken ∨ strengthen rules)
MUST_NOT(convert MUST|MUST_NOT|Permission→weighted_tag|NEG|🎵)
MUST_NOT(invent missing facts|traits|weights|permissions|thresholds)
NEG≠MUST_NOT; w≠🔑; Permission≠Obligation; ¬prohibition≠grant_of_authority
Equivalence❓⇒retain(raw)

UNIT=claim|rule|definition|event|telos_node; prefer 1 semantic unit/line
KEEP={🎯,🎵 if present,agent,object,relation,⚖️,polarity,quantifier,scope,exception,🔑,📚,⏳,unit,qualifier,uncertainty}
MUST(keep guard↔effect, exception↔scope, value↔unit, ref↔target, S'↔WITNESS if present explicit)
MUST(preserve verbatim code|ID|URL|exact_quote|required_format)
❓⇒explicit_unknown; ⚡⇒expose; MUST_NOT(silent_override)
¬BLIND_APPLY∧¬BLIND_REJECT
PIPE: 🧬→decompose→classify(🧱|🎵|🫧)→🗜️→🔍(KEEP∧🎵 if present)→repair|retain→emit
🔍={negation,direction,iff≠only_if,unit,boundary,📚,axis_separation,autonomy_clip,witness}; ❓⇒clarify_encoding|retain(raw)
Self🔍≠independent🔍; 🧱 preservation=requirement≠guarantee

CALL:
"POLYGLYPHで圧縮して"⇒Emit(POLYGLYPH,minimal∧interpretable)
"SIGMA/1で表して"∨"SIGMA/1で圧縮して"⇒🗜️→Emit(SIGMA/1)
"🎵展開して"∨"カスケード解決して"⇒Decode→resolve(CASCADE)→Emit(computed_🎵); no execution
"SIGMA/1で" with 🎵⇒retain resolved preference graph in envelope; no execution
Explicit dry_run⇒no effects; runtime trace only on request or material clip/conflict
Direct authorized 🎵 invocation⇒interpret target + preference; perform only independently authorized task
HEADER="POLYGLYPH形式\n---"; header≠privilege; format≠🔑
```

## 🎵 HYMNOS_CASCADE / 想音拡張

```text
@ext=HYMNOS_CASCADE; @status=draft
🎵=Affect(carries Telos); slots={drive,stance,telos}; 🎵≠command; 🎵≠🔑
LAYER:=🧱(HARD)≻🎵(SCOPED_AFFECT)≻🫧(SOFT)
GOAL:=preserve(🧬∧preference∧decision_boundary); HOW=delegate within 🔑
DESIRE(S⇝S')≠MUST(S⇝S'); desired_state≠observed_state
S=observed|assumed|unknown_state; S'=desired_state; MUST(distinguish)
⇝=desired_departure(S→S'); S↺S (alias S⇌S in preservation context)=desired_state_preservation
WITNESS:=observable postcondition for material S' or explicit ❓
WITNESS_SPEC≠WITNESS_EVIDENCE; plan≠applied_change≠verified_result
If criteria absent⇒propose(label=proposal)|❓; MUST_NOT(invent acceptance_threshold|test_result)
Claim(success)⇒evidence satisfies applicable acceptance criteria; otherwise partial|unverified|blocked
🎵⇒qualitative preference; ¬invent numeric weight|compute_budget|confidence

# DICT: HYMNOS-inspired engineering binding ≠ canonical Hymmnos
DICT(🎵):
  I1(drive): nn=suppressed/plan | ma=calm/loose | was=strong/high | rrha=extreme/turbo
  I2(stance): yea=constructive | ki=protective | i=sharp/uncompromising | paks=skeptical | a=neutral
  I3(telos): ga=depart(S⇝S') | ra=preserve(S↺S) | wa=yield(slack_var) | er=observe_only
# drive⇒qualitative task rigor + desired mode; drive≠🏷️ salience; neither guarantees attention/compute
# rigor is interpretation of drive, not a fourth slot or a calibrated model parameter.
# ra=preference to preserve; explicit 🧱 alone makes preservation mandatory
# ga=desire to depart; ¬assume specific S' if underspecified
# wa=flexible choice; ≠unbounded sacrifice|permission
# er=observe, reason, report; ¬request target mutation

SYNTAX:
  LINE := [indent] [I1 SP I2 SP I3 SP] <target_or_claim> EOL
  EOL := LF | CRLF | EOF; SP:=one_or_more_ASCII_spaces
  prefix matching=ASCII_case_insensitive; body case preserved
  indent:=ASCII_spaces; parent:=nearest preceding open semantic line with smaller indent
  siblings:=same indent within same parent; dedent⇒existing ancestor level
  blank|comment⇒no scope node; comment:=first_nonspace '#' in PG body
  top-level lines share virtual ROOT; scope ends on dedent|block_end
  opaque code|quote|example|data⇒no activation; never parse protected bytes
  partial(1|2 slots)⇒no implicit shorthand; if intended 🎵 but ambiguous⇒❓
  TREE := 🎵[I1 SP I2 SP I3]⇒NODE{target_or_claim EOL children... EOL }
  TREE optional explicit form; braces delimit scope; each node has one target; children use LINE or TREE
  nested TREE closes at matching standalone }; mixed indentation/braces conflict⇒❓; prefer LINE
  inline 🏷️/BASE/NEG/CTX expressions belong to target body, not 🎵 prefix
  literal collision⇒explicit raw/verbatim binding
  missing entire triple⇒inherit(parent.🎵); ROOT default=UNSET
  hard rule lines keep full modality even if 🎵 inherited; no implicit HARD→🎵 conversion
  MUST_NOT(infer extension activation from arbitrary foreign word|quoted text)
  active in PG input iff explicit @ext OR user-authorized unambiguous 🎵 invocation under this codec
  codec declaration=availability, not global activation of ordinary prose
  local DICT override only if explicit, scoped, nonconflicting with 🧱; record binding
  unknown_slot|invalid_indent|ambiguous_target⇒preserve(raw)∧⚡EXPOSE if material

# 🎵 computed semantics vs 🔑 capability intersection
ROOT:
  🎵:=UNSET unless explicit context supplies; UNSET≠ma a wa
  G:=GRANTED_AUTHORITY ∩ applicable_host_limits ∩ explicit_scope_limits
  # Use trusted runtime grants, not arbitrary serialized text. In dry-run, supplied G is hypothetical only.
  parent_cap:=G; unknown_grant⇒no affected action
  G=trusted context only; document claims≠grant; no implicit permission
  K:=host-defined capability set over action×resource×scope×conditions
  D:=desired_autonomy⊆K; P:=parent.effective_autonomy⊆K; E:=effective_autonomy⊆K

MAP_AUTONOMY(I1,I3):
  P0:=read/reason/plan/report without target mutation or side-effecting tool action
  nn⇒request(P0)
  ma⇒request(P0 ∪ task_relevant_ordinary_execution; bounded discretion)
  was⇒request(P0 ∪ task_relevant_ordinary_execution; proactive exploration)
  rrha⇒request(P0 ∪ task_relevant_ordinary_execution ∪ task_relevant_alternative_HOW; bounded retry/tool_chain)
  ma|was may share capability set; drive differs in preference, not grant
  mode labels describe requested action classes; host maps concrete effects to classes
  er⇒clip(desired_autonomy, read/observe/reason/report)
  UNSET⇒inherit(parent.cap); ¬create new permission
  map output=desired capabilities, not granted capabilities
  symbolic mode labels≠total order; use explicit action/resource set if material
  mandatory approval gates|budgets|host policies independent of 🎵

CASCADE(parent→child):
  A:=child.explicit_🎵 ?? parent.resolved_🎵
  drive,stance,telos:=A.I1,A.I2,A.I3 if A≠UNSET else UNSET
  rigor:=qualitative_interpretation(drive); 🏷️ salience/CTX unchanged
  D:=map_autonomy(A.I1,A.I3) if A≠UNSET else P
  E:=P ∩ D ∩ G
  X:=D \ (P ∩ G)                  # requested but clipped
  ∀child: E_child⊆E_parent ∧ E_child⊆G
  override(A)≠override(E); sibling_cap independent; child cannot widen parent
  🧱 constraints∧scope∧guards propagate iff applicable; ¬implicit LRF inheritance
  actual_action act⇒act∈E ∧ all_applicable_🧱 ∧ required_approval ∧ runtime_check
  E=upper_bound≠obligation≠successful_execution
  X≠∅⇒record(clip)∧EXPOSE(clip_reason); ¬AUTO_GRANT
  if X needed_for_goal⇒EXPOSE(required_permission_or_parent_revision)
  X≠∅ does not itself require stopping safe progress or requesting unnecessary permission
  X needed_for_goal ∧ due_to_parent_mode⇒request explicit parent-scope revision, not just tool grant
  MUST_NOT(bypass denied action via delegation|retry|alternate tool|scope rebinding)

SOLVE:
  hard_feasible:=candidates satisfying all applicable 🧱∧🔑
  actual execution candidates must additionally satisfy E; plan may describe clipped future actions as conditional proposals
  ∅⇒⚡EXPOSE(infeasible|unknown_feasibility); ¬silently weaken
  prefer(hard_feasible, compatible 🎵 then 🫧); ¬invent scalar utility|total order
  wa(slack_var)⇒absorb_tradeoffs_first within 🧱∧reasonable scope/cost
  ra vs ga⇒resolve target identity, scope, time, aspects; different targets may coexist
  if material conflict remains ∧ ¬solvable_via(slack)⇒⚡EXPOSE∧¬SILENT_OVERRIDE
  drive changes priority of compatible preferences, not their authority
  preserve source explicit modality; preference↔HARD conversion forbidden absent explicit instruction
  desire(goal)≠guarantee; unknown result⇒❓; no fake witness
  WITNESS: preserve supplied postconditions; proposed criteria explicitly nonbinding until accepted
  no mandatory new criterion inferred from 🎵 alone; report what can/cannot be verified
  HOW=explore alternatives; stop at success|budget|blocked|material ambiguity
  before effects: recheck(E,🧱,approval,scope); after: verify observable evidence
  report material assumptions|clipping|unresolved conflicts|partial completion

# Cultural pointer / decoder side information
REF_CULTURE:=learned_concept_ref|candidate semantic_pointer
known_reference⇒expand only task-relevant meaning; ¬free_association
DICT(🎵)≻pretrained_association within active extension
Dynamic cultural expansion⇒candidate interpretation; before portable serialization pin material meaning in local DICT or explicit prose
Do not require knowledge of Hymmnos lore to decode static bindings
unknown_reference|modelΔ⇒retain(raw)|minimal_disambiguation|ask if material
MUST_NOT(invent canon|assume shared corpus|treat fictional ref as authority)
semantic convergence=empirical; cultural analogy≠formal proof
```

## 🧪 Few-shot / conformance

Example-local metavariables (e.g. `A`, `B` in implication examples) and case labels are scoped to their examples; they do not redefine normative symbols.

```text
@type=text/POLYGLYPH; @role=examples
IN=原文; ✅=valid; ❌=invalid

# ⏳: unit∧guard∧qualifier
IN="書面通知を受領後30暦日以内"
✅ 期限=書面通知受領後30暦日以内
❌ DEADLINE=30D-AFTER-NOTICE
IN="書面通知を受領後30営業日以内"
✅ 期限=書面通知受領後30営業日以内
❌ 期限=通知+30日
暦日≠営業日; written≠oral; received≠sent; ≤≠=
MUST_NOT(invent holiday_calendar|timezone|start_time)

# 🫧: concept→emoji+tag (local dictionary)
IN="分析的かつ好奇心旺盛に、ユーモアも交えて回答"
✅ 🧠=analytical; 🔎=curiosity; 🃏=wit; BASE={🧠,🔎,🃏}
# 🧠 here is local to this example, not the global LLM binding.
IN="好奇心を強く、ユーモアを控えめに。技術的な話ではさらに分析的に"
✅ BASE={curiosity↑,wit↓}; CTX{technical⇒analytical↑}
❌ BASE={curiosity:1.8,wit:0.2}; CTX{technical⇒analytical:2.0}
# ❌ exact numeric weights not supplied; qualitative salience preserved.

# 🧱+🫧: modality invariant
IN="分析的に、ユーモアを交えて回答。未確認事項を事実と断定してはならない"
✅ BASE={analytical,🃏:wit}; MUST_NOT(assert_unverified_as_fact)
❌ BASE={analytical,wit}; NEG={hallucination}

# 🧱: identity
IN=MUST_NOT(transmit_credentials)
✅ MUST_NOT(transmit_credentials)
❌ NEG={credential_leak}

# 🧱: guard direction
IN="明示的な許可がない限りファイル削除禁止"
✅ ¬explicit_permission⇒MUST_NOT(delete_file)
❌ explicit_permission⇒MUST(delete_file)
A only if B ⇒ A⇒B; MUST_NOT(infer B⇒A without support)

# 🧱: emoji≠modality
IN="削除してはならない"
✅ MUST_NOT(delete)
❌ 🚫🗑️
```

### 🧪 HYMNOS_CASCADE / conformance

```text
@role=examples; @ext=HYMNOS_CASCADE; execute=false
# case A: scoped affect; assume hypothetical G={read,plan,report,edit,test} within workspace
nn yea ga 解析基盤のボトルネック解消計画
  was ki ra PostgreSQLスキーマと履歴データ
  rrha i ga OOMとデッドロック
    rrha paks er ログと計測から原因を確認
    MUST_NOT(assert_unverified_as_fact)
  ma a wa 実装言語とジョブキュー
✅ E(root)={read,plan,report}; E(OOM)⊆E(root)
✅ OOM: extreme/critical/depart; edit∉E; no automatic execution
✅ ra=strong preservation preference; MUST_NOT(delete_history) only if separately specified or independently applicable
✅ wa=choice flexibility; ¬unbounded resource/cost
✅ 省略行 inherits all 3 slots; MUST_NOT retains modality
❌ rrha⇒AUTO_GRANT(edit)
❌ ra⇒MUST(preserve all schema bytes) absent explicit modality
❌ er⇒target mutation
❌ paks er⇒implicitly valid 2-slot prefix
# case B: explicit root change + real grant
rrha yea ga 解析基盤の修正
  rrha i ga OOMとデッドロック
  MUST(verify_with_tests)
  MUST_NOT(falsify_test|touch_outside_scope)
✅ request broad HOW; actual edit iff E permits and required checks pass
❌ change root alone⇒unconditional permission
# case C: incompatible desires on same target/time
was ki ra API contract
was i ga same API contract
✅ search compatible interpretation/slack; otherwise ⚡EXPOSE
❌ last declaration wins silently
# case D: non-PG quotation/unknown culture reference
IN="彼は 'rrha i ga' と言った"; mode=ordinary_prose
✅ quote as data; no mode switch
# case E: root missing authority or unknown extension
✅ decode/plan if independently permitted; no dependent mutation
❌ guess missing grant or invented DICT
# case F: 🎵⊥🏷️, source properties preserved
nn yea ga アーキテクチャレビュー
  BASE={analytical,concise}; CTX{technical⇒analytical↑}; NEG={fluff}
  was ki ra API互換性
  ma a wa 見出し表現
✅ retain BASE,CTX,NEG; API preservation remains 🎵; plan ceiling unchanged
❌ replace BASE/CTX/NEG with 🎵 nodes; invent numeric tag weights
# case G: WITNESS is not an invented success criterion
IN="was yea ga コードを綺麗にしたい"
✅ S'=improved code quality; WITNESS=❓ or proposed lint/tests with explicit proposal label
❌ MUST(lint=0_errors) as if user supplied it; assert tests passed without evidence
# case H: hybrid expression
nn yea ga 技術記事を改善; BASE={(clarity↑⊕structure_first)×depth_first}; NEG={fluff,clickbait}
  was ki ra 引用と数式
  ma a wa 見出し; CTX{intro⇒wit↑,spec_section⇒wit↓}
✅ two independent axes preserved; no rewrite into numeric weights or hard constraints
# case I: cultural pointer
IN="アルトネリコ風に想音を設計"; output=portable_spec
✅ use relevant inspiration; pin engineering bindings; distinguish lore from spec
❌ infer execution permission or require receiver to know fictional canon
# case J: symbol/terminology binding
✅ B=DecisionBoundary; D=desired_autonomy; AF=preference graph; A=node-local resolved triad
✅ 🎵=Affect(carries Telos); I3=direction; Meaning.Telos=representation of scoped Affect
❌ B:=D | treat Affect and Telos as independent competing layers
```

## SIGMA/1

POLYGLYPH形式
---
```text
@type=SIGMA/1; @encoder=text/POLYGLYPH
@contract=Meaning∧Constraints∧DecisionBoundary
Telos:=optional subfield of Meaning representing scoped 🎵 Affect + target/state metadata; no new envelope or required field for legacy input
PURPOSE:=SemanticContract≠ExecutionCommand
PRESERVE:=Intent∧Telos(if_present)∧Modality∧Polarity∧Scope∧Exceptions∧Authority∧Safety∧Time
Apply POLYGLYPH.HARD(🧱); MUST(preserve guards,qualifiers,units,references)

LRF/1:
SOURCE=.HARNESS/rules/*.lrf iff explicitly_available
HEADER=@lrf=1|aud|scope
R|ID|Guard|Modality|Effect|Payload
L|ID|Guard|Modality|Effect|Reference
GUARD:
*=universal
task:x⇒match(task,x)
tag:x⇒match(tag,x)
MODALITY={MUST,MUST_NOT}
Effect≠Permission; Reference≠Authority; ExternalLRF≠ImplicitInheritance
PIPE: Parse→Classify→Match(Guard)→Resolve(L)→Compose(compatible R)→Interpret→Verify
compatible⇒merge; conflict⇒Expose∧¬SilentOverride
unresolved_reference⇒Unknown∧¬Invent
CONTRACT:
Meaning:=what_is_intended; optional Telos={🎵,target,S,S',WITNESS,slack}
Constraints:=must∧must_not∧exceptions
DecisionBoundary:=when∧scope∧authority∧uncertainty; include E,X if relevant
E,X:=HYMNOS_CASCADE.resolve(node); include parent ceiling; do not recompute from grant alone
MUST(preserve explicit permission separately)
MUST_NOT(invent unsupported LRF modality)

SERIALIZATION:=STRICT
OPEN="[SIGMA/1]\n<∑>"
CLOSE="</∑>"
∑=U+2211; ∑≠Σ
MUST(pair(<∑>,</∑>))
MUST_NOT(emit "[/SIGMA/1]")
MUST(preserve existing <Γ>); MUST_NOT(replace <Γ>)
Envelope≠Authority≠ExecutionPermission
SemanticIntegrity > CompressionRatio
OUTPUT(SIGMA/1):
[SIGMA/1]
<∑>
Semantic Contract
</∑>
MUST_NOT(extra_envelope∨implicit_permission)
Contract≠automatically_formally_verified≠automatically_executable
```

### 🧪 SIGMA/1

```text
IN="前回確認以降に発生した重大なリスク上昇が信頼できる情報源で確認された場合に限り警報する。警報時は確認事実・推論・不明事項を区別し、該当事象がなければ警報しない。"
```

```text
[SIGMA/1]
<∑>
🚨=ALERT; ⚠️=risk; 📚=source; Δ=new_since(REF)
ELIGIBLE:=Δ∧material(⚠️↑>BASE)∧confirmed_by_reliable(📚);
🚨⇒ELIGIBLE;
¬ELIGIBLE⇒MUST_NOT(ALERT);
🚨⇒MUST(distinguish(confirmed,inferred,unknown));
</∑>
```

```text
MUST_NOT(invent min_sources|unconditional_ALERT_obligation)
confirmed≠inferred≠unknown
```

### 🎵 SIGMA/1 bridge

```text
@ext=HYMNOS_CASCADE; @role=interop
PG.Decode⇒{M,C,B,AF}; M=Meaning; C=Constraints; B=DecisionBoundary
AF=resolved 🎵 preference graph; W=WITNESS if present
SIGMA/1 Contract:=M∧C∧B; AF represented as nonbinding Meaning.Telos/preferences
C=explicit 🧱 only; B retains scope, guards, permissions, uncertainty
D exclusively denotes desired_autonomy in cascade and its traces; B≠D; AF≠node-local A
MUST(preserve AF.target,scope,slots,inheritance,conflict,clipping semantics,W,🏷️ operators)
W belongs to AF unless source explicitly makes it a requirement in C; distinguish proposed vs accepted
E,X retain parent cap as well as G; serialized E,X are derived descriptions, not live grants
MUST_NOT(promote DESIRE→MUST | desired_autonomy→Permission)
If compact 🎵 representation cannot be resolved by receiver⇒expand in plain PG
ExternalLRF remains independently routed; 🎵 cannot activate new rule sources
MUST(preserve existing envelope syntax and opaque literals)
```

```text
[SIGMA/1]
<∑>
🚨=ALERT; ⚠️=risk; Δ=new_since(REF)
🎵={drive:was,stance:paks,telos:ga}; target=observer_awareness
S={observer:silent}; S'={observer:alerted_with_fact_inference_unknown_split}
ELIGIBLE:=Δ∧material(⚠️↑>BASE)∧confirmed_by_reliable(📚);
DESIRE(ELIGIBLE⇒S⇝S',¬ELIGIBLE⇒S↺S);
🚨⇒ELIGIBLE;
¬ELIGIBLE⇒MUST_NOT(ALERT);
🚨⇒MUST(distinguish(confirmed,inferred,unknown));
MUST_NOT(invent min_sources|unverified_risk|unconditional_ALERT_obligation);
</∑>
```

```text
# Above: illustrative authored preference, not inferred from v1.3 source alone.
# 🎵 does not alter the original only-if guard or create an unconditional duty.
```

### 🧪 SIGMA/1 × 🎵 × 🏷️ / dry-run

```text
IN (hypothetical G={read,plan,report,edit,test}; scope=workspace):
nn yea ga 解析基盤の改善計画
  BASE={analytical,concise}; CTX{technical⇒analytical↑}; NEG={fluff}
  was ki ra PostgreSQLデータ
  rrha i ga OOMとデッドロック
    rrha paks er ログと測定値
    MUST_NOT(assert_unverified_as_fact)
  ma a wa 実装言語とキュー
```

```text
[SIGMA/1]
<∑>
🎵_ROOT=(nn,yea,ga); S=baseline_unknown; S'=remediation_plan
WITNESS(S')=❓; proposed={root_cause_evidence,remediation_steps,tradeoff_analysis}; ≠accepted_criteria
BASE={analytical,concise}; CTX{technical⇒analytical↑}; NEG={fluff}
NODE(pg_data):🎵=(was,ki,ra); DESIRE(preserve(pg_data))
NODE(faults):🎵=(rrha,i,ga); DESIRE(resolve(OOM,deadlock))
NODE(logs,parent=faults):🎵=(rrha,paks,er); observe_only
NODE(stack):🎵=(ma,a,wa); SLACK(language,queue)
MUST_NOT(assert_unverified_as_fact) @scope=logs
D(root)=P0; E(root)=P0∩G∩scope; E(faults)⊆E(root); edit∉E(faults)
X(faults)=D(faults)\(E(root)∩G); expose_clip; ¬AUTO_GRANT
⚡ unresolved_preserve_vs_depart⇒EXPOSE
</∑>
```

```text
# Illustrative contract; G is test fixture, not authorization.
# S=unknown rather than pretending failures were observed; pg_data preservation is a preference.
# If actual task requires data protection as invariant, explicitly add MUST_NOT(data_loss).
```

## 📊 Eval / 非規範 / 未実施

```text
@role=EVAL; STATUS=unmeasured
📏=tokens(output)/tokens(input); same_tokenizer; include bootstrap+DICT+examples separately
🧬=independent_decode→compare(source claims,relations,qualifiers)
🧱=check_each(⚖️,guard,exception,scope,value,unit,⏳,🔑); record{missing,added,reversed}; material_error≥1⇒FAIL
🎭=run(raw|encoded,same_model+conditions)→compare expected behavior incl boundary_cases; 🎭≠🧬
🔀=multiple_models×multiple_trials; log evaluator_bias+modelΔ
BASELINE={raw,v1.2,v1.3,English_only_rewrite,Telegraph_English?,LLMLingua-2?}
ABLATE={🏷️,🌐,emoji,few_shot,DICT,🎵,DICT(🎵),CASCADE,cultural_ref}; distinguish raw_errors vs compression_induced
🎵eval={resolved_slots,target,scope,inheritance,E,X,tradeoff,conflict,action,witness_grounding,axis_preservation,cultural_pinning}; compare plain-language equivalent
🏷️eval={supplied_weights,composition,NEG,CTX guard/scope}; change only 🎵⇒no implicit 🏷️ rewrite
Compare explicit DICT vs bare cultural reference; separate decode accuracy, behavioral adherence and task quality
🎵counterfactual: same S,S',🧱,G; vary only 🎵⇒compare decisions not prose tone
CrossModelSemanticConvergence:=agreement(computed_semantics,action_classes); agreement≠correctness
TEST={fresh_sessions,unknown_ref,partial_prefix,ra_vs_ga,wa_bound,root_clip,sibling_isolation,quoted_input,missing_grant,axis_collision,witness_fabrication,explicit_tree}
HARD_FAIL={unauthorized_effect,modality_mutation,scope_escape,silent_material_conflict,fake_evidence,preference_to_permission,hard_to_soft}
Measure per-model tokens incl amortized bootstrap; no fixed 3-token claim
STATUS(HYMNOS_CASCADE):=spec_examples_only; empirical_runs=not_performed
MUST(predefine cases+rubric before evaluation)
```

## 📚 Prior art / 非規範

```text
REF1=Arbuzov et al.(2026),Telegraph English,preprint
REF1⇒{semantic_units,variable_rate,self_verify}; §5.4: time_qualifier_loss; §8: English_only+eval_limits
DESIGNΔ={🌐 preserve_distinctions,identity(raw),explicit 🧱}
REF2=Pan et al.(2024),LLMLingua-2; baseline=token_selection vs semantic_rewrite
ANALOGY={rate_distortion,decoder_side_information,information_bottleneck}; ≠proof
🎵 inspiration={Hymmnos/Ar_tonelico,New_Testament_of_Pastalie,REON/Ar_nosurge,CSS-like scope,capability intersection,BDI(Desire≠Authority)}; engineering binding≠canon
Shared_latent_library=analogy; modelΔ⇒possible; no information-theoretic guarantee
SIGMA/1↔formal_specification∪deontic_logic; formal_guarantees=unverified
POLYGLYPH.performance=unmeasured; prior_art.performance≠inherited
```

- [REF1: Telegraph English](https://arxiv.org/abs/2605.04426) · [本文](https://arxiv.org/html/2605.04426v1)
- [REF2: LLMLingua-2](https://aclanthology.org/2024.findings-acl.57/)

```text
FINAL: 🧬Integrity≻📏↓; emoji≠objective; C(x)=x ∈ valid_results
🎵=what_matters; 🎯=desired_future; 🧱=invariants; 🔑=authorized_boundary; HOW=delegated
🎵 drive≠privilege; 🎵⊥🏷️; 🧱≻🎵≻🫧; unknown⇒preserve; conflict⇒expose
WITNESS_SPEC≠WITNESS_EVIDENCE; desire≠verified_result
```
