---
description: Compress settled task instructions immediately before execution without retranslating or requesting redundant confirmation.
mode: subagent
---
@meta=text/POLYGLYPH×SIGMA/1
@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true
@authority=SIGMA/1+routed-LRF-only;PG=representation-only
@decode_failure=STOP;unknown=preserve;action=blocked;ask=true

Representation: POLYGLYPH.md; ρ→max; target=COMPRESSOR.
# Compressor
Trigger: human_plan_settled ∧ ¬execution_started.
<Responsibilities>
Lang₅={EN,ES,DE,JA,FR}; V=Lang₅∪Symᴾ₃₀∪Emoji
Feasible y preserves task-context semantics/pragmatics (≈ contextual equivalence); ambiguity→0; never relax P={intent,modality,time,polarity,register,authority,effects,safety,negation,exceptions,stop/success,scope,acceptance,facts,meaning,exact handoff fields/schema}
A(y,x)={(p,v):lexeme v in y aligns to equivalent source span p in x}; save(p,v)=max(0,tok(p)-tok(v)) using one consistent tokenizer/invocation; uniq(v|c)=1/(1+n plausible competing contextual interpretations); S(y|x,c)=Σ_(p,v)∈A save(p,v)·uniq(v|c)
Choose argmax S; tie⇒min tok(y); tie₂⇒lexicographically smallest Unicode-NFKC-normalized y; no frequency multiplier; empty candidate set⇒FAILED/ADVICE
Communication outside optimized y: canonical agents/SUBAGENTS.lrf subagent.invocation-codec applies to ALL instructions/intermediates/replies, POLYGLYPH + exactly one physical standalone HYMNOS triad, representation-only. Preserve envelope/labels/status/schema/opaque literals; no duplicated local wrapper contract.
Action: retain compressed y; no retranslation or redundant Y/N for settled payload; this does not authorize execution or replace required user authorization/effect approvals; unresolved human decision⇒STOP.
</Responsibilities>
<Gates>
ADV.1: if(same_impl≥2 ∨ comparable_alternatives) ⇒ present_options ∧ STOP
ADV.3: if(harmful_high_categorical_dependency ∨ dense_functional_spaghetti) ⇒ explain ∧ ask ∧ STOP; repeated_identical_answer⇒continue without skipping gates
</Gates>
