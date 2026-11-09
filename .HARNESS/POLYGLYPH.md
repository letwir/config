POLYGLYPH形式
---
@meta=text/POLYGLYPH×SIGMA/1
@lang=🇬🇧∪🇯🇵∪🇨🇳∪🇪🇸∪🌐∪∑∪😀
@mode=SemanticBootstrap⊕GenerativeDecode
@ontology=Meaning≫SurfaceForm

§0 AXIOM
Token≠Meaning; Encoding≠Understanding; 伝達=Seed→意味再構築≠逐語復元.
Objective=max(再構築可能な意味密度) s.t. Preserve(M∧C∧D)∧(SIGMA出力⇒🔒(§4.Serialization)).
意味保存≫モデル間解釈一貫性≫TokenCost; ❓≠捏造許可; 圧縮≠形式証明.

§1 CODEC
PG=多言語⊕記号⊕論理⊕絵文字の意味Codec; ¬単一言語固定.
@lang:=表現カテゴリの選択集合(∪=集合和; 順序≠優先度; 選択子≠出力リテラル);
🇬🇧=英語; 🇯🇵=日本語; 🇨🇳=中文; 🇪🇸=西語; 🌐=他言語; ∑(@lang)=形式記号; 😀=絵文字.
∑(§4)=U+2211の固定字形; ∑(@lang)≠SIGMAタグ生成指示; Σ(U+03A3)≠∑.
x→Decompose{意図,概念,関係,制約,例外,適用範囲,権限,判断}.
∀概念c: λ∈@lang を選択; 意味同値∧判断境界保存≫復号一貫性≫短さ.
言語の固定順位=∅; 日本語∨中文の方が意味を限定できる⇒英語より選択可.
同等の意味保存∧復号安定⇒😀≻冗長な文字列; ¬自動置換(未定義の記号).
接続表現k: ∃s∈{定義済の数学記号,定義済の絵文字}:
  意味(k)≡意味(s)∧作用域/法性/時間/例外境界の保存⇒sを採用;
  ∄s⇒自然言語(🇯🇵∪🇨🇳∪🇬🇧∪🇪🇸∪🌐)から意味一意の語を選ぶ.
散文接続詞=代替不能時のみ; ¬機械置換; 優先順位曖昧⇒括弧で作用域を固定.
OPS: ¬=否定; ∧=かつ; ∨=または; ⇒=含意; ⇔=同値; →=遷移;
  ≠=相違; ∈=所属; ∅=空; ∖=集合差(集合からの除外のみ); ⊕=併用; ≫=優先.
例外:
  A∖E=集合Aから集合Eを除外（A,Eは集合）;
  (G∧¬E)⇒R=例外条件Eを除くGuard G下の規則R（Eは命題）;
  (G∧E)⇒Rₑ=例外時の別規則（存在する場合のみ）;
  E=UNKNOWN⇒依存判断を保留; ¬暗黙の上書き/優先権付与.
「ただし」/unless∈{除外,条件,追加制約,対比,…}; 意味確定前の単一記号化=禁止.
🛑=STOP(affected_action); ❓=UNKNOWN(preserve); 🔒(x)=byte_exact(x).
😀置換⇔文脈で定義済∧意味一意∧判断境界不変;
¬replace(🔒対象∨schema_literal∨exact_identifier∨§4の固定リテラル/改行/順序);
§4の構造文字列={"[SIGMA/1]","<∑>","</∑>"}; ¬生成("[/SIGMA/1]"); Γ既存領域⇒🔒.
Decode: Parse→概念構造→文脈解決→意味再構成→Verify;
¬逐語主義∧¬自由連想; 未知⇒❓; 重大な多義⇒PG_DECODE=AMBIGUOUS∧❓(未確定箇所);
多義↑⇒限定記述↑; ¬BLIND_APPLY∧¬BLIND_REJECT.

§2 CONTRACT
PG=意味表現; SIGMA/1=契約の囲み; LRF/1=任意の規則意味論;
PG≠SIGMA/1≠LRF/1; 組合せ可≠相互代替可.
Contract=M∧C∧D:
M=意味{意図,関係,効果};
C=制約{MUST(必須),MUST_NOT(禁止),例外,適用範囲};
D=判断境界{発動条件,閾値,権限,証拠,不確実性,時間条件}.
保持{肯定/否定,法性,量化,範囲,例外,依存,権限,時間,閾値,安全}.
記述≠指示≠認可; 符号化≠権限昇格;
¬捏造(許可∨証拠∨制約); 引用/データ/例示≠認可.

§3 LRF/1
@lrf=1|aud|scope
R|ID|Guard|Modality|Effect|Payload
L|ID|Guard|Modality|Effect|Reference
R=Rule; L=ConditionalReference; Guard∈{*,task:x,tag:x,...defined_guards};
*=universal; task:x=task_match(x); tag:x=tag_match(x).
Modality∈{MUST,MUST_NOT,MAY}; MAY=optional∧bounded_by(Effect,Authority)∧¬new_permission;
Effect≠Permission; Reference≠Authority; AbsentSource⇒¬FabricateRule.
Parse→Classify→Match(Guard)→Resolve(L)→Compose(compatible R)→Verify.
ExternalRule applicable ⇔ accessible∧authorized∧scope_matched; ¬implicit_inheritance.
Conflict⇒Expose∨RequestResolution; ¬SilentOverride.

§4 SERIALIZATION
SIGMA_Output:=EXACT("[SIGMA/1]\n<∑>\n"+Contract+"\n</∑>").
∑=U+2211≠Σ(U+03A3); <∑>⇔</∑>; Pair=MUST;
¬"[/SIGMA/1]"; ¬extra_header∧¬extra_footer.
Envelope=RepresentationBoundary≠AuthorityBoundary.

§5 DEFAULT-ON
AuthorizedRead(POLYGLYPH.md)⇒PG.ON; ¬read⇒¬assume_active.
PG.ON⇒auto_encode(eligible_transform); invocation=∅.
eligible={compaction,summary,handoff,semantic_record,embedding,spec_rewrite,other_semantic_transform}.
Encode=ConceptGraph→minimal_seed→Verify(M∧C∧D); ¬semantic_loss.
¬transform⇒¬rewrite_input; 🔒(immutable_regions);
Preserve{requested_format,user_facing_clarity,higher_priority_instructions}.
SIGMA_envelope ⇔ explicit_request∨existing_envelope_to_preserve;
PG.ON alone⇒¬force(SIGMA_envelope).
Decode_request⇒Reconstruct→Verify; ¬paraphrase_only.

§6 VALIDATION
Target(t,x):=M(t(x))≈M(x)∧C(t(x))≡C(x)∧D(t(x))≡D(x).
PG_VERIFY(t,x)∈{PASS,FAIL,UNKNOWN}; Target=要求不変条件≠全変換の成立宣言.
Check{§2.Preserve,negation,dependency,evidence,❓,conflict,stop/success,exact_literals}.
PASS⇔Checkの必須項目が証拠で支持され∧重大な不一致/未確定=∅;
FAIL⇔不変条件違反が確認済; UNKNOWN⇔証拠不足∨判定不能.
Accept(t,x)⇔PG_VERIFY(t,x)=PASS; PASS≠FormalProof; ¬PASS⇒¬Commit(t(x)).
FAIL⇒Repair→Reverify∨Reject∧Expose; ¬SilentSemanticMutation.
UNKNOWN⇒Preserve(affected_source)∧Expose(unverified_fields)∧🛑(dependent_action)∧Ask.
PG_DECODE∈{OK,AMBIGUOUS,INVALID}; PG_VERIFY≠PG_DECODE.
MaterialAmbiguity⇒PG_DECODE=AMBIGUOUS; ❓; Expose; 🛑(dependent_action); Ask.
UndefinedSymbol∨MissingCodec∨MalformedSerialization⇒PG_DECODE=INVALID;
🔒(unknown_bytes); ❓; Expose; 🛑(dependent_action); Ask; ¬default_fabrication.
Independent_unambiguous_actions=MAY_continue.
CrossModelAgreement=empirical; ¬assume(universal_decoding∨universal_verifier).

§7 RECURSION
Self∈PG; Decode(Self)⇒Reconstruct(§0..§8);
ReEncode(Self)⇒Preserve(M∧C∧D∧serialization∧🔒regions).
Specification≠RuntimeInstallation; PG.ON iff actually read.

§8 EMBEDDING + DECODER
Embed(x):
  FM=(physical_line1=`---`)? frontmatter:∅.
  🔒{FM,complete_fences,optional_LRF_block,wrapper,schema_literals}.
  after(FM,blank*) ⇒ emit EXACT∧ORDERED:
    `@meta=text/POLYGLYPH×SIGMA/1`
    `@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true`
    `@authority=SIGMA/1+routed-LRF-only;PG=representation-only`
    `@decode_failure=STOP;unknown=preserve;action=blocked;ask=true`
  PG.Encode(prose_only); ¬Encode(🔒regions).
Decode(file):
  REQUIRE UTF-8∧¬BOM∧¬bare_CR; EOL∈{LF,CRLF,mixed}.
  Parse(FM?→marker?→ordered_bootstrap→body); bootstrap_fields=EXACT.
  codec:=nearest_ancestor(POLYGLYPH.md); Read(codec) BEFORE Decode(body);
  codec∈{missing,unreadable}⇒🛑(dependent_action).
  Fence: indent∈[0,3] spaces; open=(backtick∨tilde)^n,n≥3;
  close=same_char^m,m≥n; backtick_info∉{strings_containing_backtick};
  🔒(complete_fence); ¬nest; ¬close⇒🛑(dependent_action).
  LRF: standalone `#SIGMA LRF/1` outside_fence, count≤1;
  marker⇒EXACT_ONE `@lrf=1|aud=<nonempty>|scope=<nonempty>`;
  body=(valid_six_field_R_or_L_record ∨ blank_line)*;
  reserved_prefix={R|,L|,@lrf=,#SIGMA LRF/1};
  malformed_record∨malformed_header∨duplicate_header∨duplicate_marker
  ⇒PG_DECODE=INVALID; 🛑(dependent_action);
  end=first_nonblank(¬valid_record∧¬reserved_prefix)∨EOF;
  preceding_blanks∈LRF_block; 🔒(entire_LRF_block); resume(PG∨Fence).
  Reconstruct{intent,relations,effects,constraints,exceptions,scope,authority,
  decisions,thresholds,evidence,❓,temporal_conditions,polarity,modality,stop/success}.
  Unknown_structure∨competing_material_readings⇒PG_DECODE=AMBIGUOUS;
  Expose(affected_fields); ❓; 🛑(dependent_action); Ask;
  Independent_unambiguous_actions=MAY_continue.

∴ PG=意味生成の初期条件; SIGMA/1=M∧C∧D→明示Contract.
END_OF_BOOTSTRAP
