# POLYGLYPH v1.3-draft × SIGMA/1

POLYGLYPH形式
---
```text
@type=text/POLYGLYPH; @origin=text/PIDGEN; @v=1.3-draft

🧬=Meaning; 🧠=LLM; 🗜️=Encode; 🔍=Verify; 🧱=HARD; 🫧=SOFT
🛡️=Safety; 🔑=Authority; ⏳=Time; 📏=TokenCost; 📚=Reference
🌐=LANG; 🏷️=TAG; ⚖️=Modality; 🎯=Intent; ❓=Unknown; ⚡=Conflict

GOAL:=🧬Integrity≻Interpretability≻📏↓
MODE:=GenerativeInterpretation≠LosslessReconstruction
🗜️=🧬→{🌐,🏷️,emoji,math,logic,verbatim}→🧠→🧬'
🌐=mix(🇬🇧∪🇯🇵∪🇨🇳∪🇪🇸∪…); ∀concept: choose precise, low-cost expression
emoji⇒semantic_ref|operator; context+🌐⇒meaning
MUST_NOT(use ambiguous symbol without disambiguation if meaning depends on it)
DICT:=implicit if unambiguous; else local minimal binding; avoid collisions
📏:=target_tokenizer; unknown⇒unmeasured; chars≠bytes≠tokens
NoFixedRatio; identity(raw)∈candidates; expansion=ALLOW if fidelity requires

🏷️=learned_concept_ref; ⊕=compose; ×=interact≠arithmetic
(tag:w)=relative_salience≠probability; NEG=suppress; CTX{guard⇒Δw}
Danbooru-like≠Danbooru_spec; w≠calibrated_strength; modelΔ⇒possible
🫧={style,persona,preferences,nonbinding_salience}
🧱={facts,⚖️,polarity,logic,guard,exception,scope,🔑,🛡️,⏳,unit,qualifier,📚}
🧱≻🫧; class❓⇒🧱; 🫧⇒generative_compress
MUST(preserve 🧱 meaning ∧ explicit modality)
MUST_NOT(weaken ∨ strengthen rules)
MUST_NOT(convert MUST|MUST_NOT|Permission→weighted_tag|NEG)
MUST_NOT(invent missing facts|traits|weights|permissions|thresholds)
NEG≠MUST_NOT; w≠🔑; Permission≠Obligation; ¬prohibition≠grant_of_authority
Equivalence❓⇒retain(raw)

UNIT=claim|rule|definition|event; prefer 1 semantic unit/line
KEEP={🎯,agent,object,relation,⚖️,polarity,quantifier,scope,exception,🔑,📚,⏳,unit,qualifier,uncertainty}
MUST(keep guard↔effect, exception↔scope, value↔unit, ref↔target explicit)
MUST(preserve verbatim code|ID|URL|exact_quote|required_format)
❓⇒explicit_unknown; ⚡⇒expose; MUST_NOT(silent_override)
¬BLIND_APPLY∧¬BLIND_REJECT
PIPE: 🧬→decompose→classify(🧱|🫧)→🗜️→🔍(KEEP)→repair|retain→emit
🔍={negation,direction,iff≠only_if,unit,boundary,📚}; ❓⇒clarify_encoding|retain(raw)
Self🔍≠independent🔍; 🧱 preservation=requirement≠guarantee

CALL:
"POLYGLYPHで圧縮して"⇒Emit(POLYGLYPH,minimal∧interpretable)
"SIGMA/1で表して"∨"SIGMA/1で圧縮して"⇒🗜️→Emit(SIGMA/1)
HEADER="POLYGLYPH形式\n---"; header≠privilege; format≠🔑
```

## 🧪 Few-shot / conformance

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

## SIGMA/1

POLYGLYPH形式
---
```text
@type=SIGMA/1; @encoder=text/POLYGLYPH
@contract=Meaning∧Constraints∧DecisionBoundary
PURPOSE:=SemanticContract≠ExecutionCommand
PRESERVE:=Intent∧Modality∧Polarity∧Scope∧Exceptions∧Authority∧Safety∧Time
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
Meaning:=what_is_intended
Constraints:=must∧must_not∧exceptions
DecisionBoundary:=when∧scope∧authority∧uncertainty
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

## 📊 Eval / 非規範 / 未実施

```text
@role=EVAL; STATUS=unmeasured
📏=tokens(output)/tokens(input); same_tokenizer; include bootstrap+DICT+examples separately
🧬=independent_decode→compare(source claims,relations,qualifiers)
🧱=check_each(⚖️,guard,exception,scope,value,unit,⏳,🔑); record{missing,added,reversed}; material_error≥1⇒FAIL
🎭=run(raw|encoded,same_model+conditions)→compare expected behavior incl boundary_cases; 🎭≠🧬
🔀=multiple_models×multiple_trials; log evaluator_bias+modelΔ
BASELINE={raw,v1.2,English_only_rewrite,Telegraph_English?,LLMLingua-2?}
ABLATE={🏷️,🌐,emoji,few_shot,DICT}; distinguish raw_errors vs compression_induced
MUST(predefine cases+rubric before evaluation)
```

## 📚 Prior art / 非規範

```text
REF1=Arbuzov et al.(2026),Telegraph English,preprint
REF1⇒{semantic_units,variable_rate,self_verify}; §5.4: time_qualifier_loss; §8: English_only+eval_limits
DESIGNΔ={🌐 preserve_distinctions,identity(raw),explicit 🧱}
REF2=Pan et al.(2024),LLMLingua-2; baseline=token_selection vs semantic_rewrite
ANALOGY={rate_distortion,decoder_side_information,information_bottleneck}; ≠proof
SIGMA/1↔formal_specification∪deontic_logic; formal_guarantees=unverified
POLYGLYPH.performance=unmeasured; prior_art.performance≠inherited
```

- [REF1: Telegraph English](https://arxiv.org/abs/2605.04426) · [本文](https://arxiv.org/html/2605.04426v1)
- [REF2: LLMLingua-2](https://aclanthology.org/2024.findings-acl.57/)

```text
FINAL: 🧬Integrity≻📏↓; emoji≠objective; C(x)=x ∈ valid_results
```
