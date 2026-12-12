# .harness ガイド（日本語）

## 導入

Windows は `./INSTALL-HARNESS.ps1 -DryRun` で確認後に実行、Unix系は `./INSTALL-HARNESS.sh --dry-run` の後に実行します。必要なら `-HomePath 'C:\temp\harness home'` / `--home '/tmp/harness home'` でテスト用ホームを指定します。既存物との競合は上書きされません。

## 機能と参照範囲

Pi の `~/.pi/agent` と Gemini CLI の `~/.gemini` に共有リソースへのリンクを作成します。Gemini には `AGENTS.md` を `GEMINI.md` としてリンクします。リンクは Pi と Gemini の機能を同じにせず、権限も付与しません。agy は Pi ではなく別の呼び出し経路です。

Pi の依頼例: `was yea ga 空入力を安全に扱う`。🎵は任意の希望表現です。呼び出し側が Pi/agy と利用可能なモデル・推論レベルを選びます。LLM 間の指示・返信には人向けの任意例とは異なり、各メッセージに standalone HYMNOS triad が必須です。POLYGLYPH v1.4.2-draft は表現形式、SIGMA/1 は意味契約の枠で、権限ではありません。

## Pi の圧縮機能

組み込み `/compact [instructions]` は手動圧縮コマンドで、任意の instructions で要約の焦点を指定できます。`/compress [instructions]` は `~/.pi/agent/extensions/polyglyph-compaction.ts` が登録する別名です。extension の導入・変更後は `/reload` で再読込します。自動圧縮は第3のトリガーで、3経路とも同じ `session_before_compact` hook を通ります。共有リンクの作成だけでは extension は有効になりません。導入節の dry-run はインストーラー専用で、圧縮の dry-run ではありません。

## 想音（🎵）と権限

想音は drive・stance・telos の3スロットです。`nn/ma/was/rrha` は駆動と rigor の定性的表現、`yea/ki/i/paks/a` は stance、`ga/ra/wa/er` は希望する方向を表します。例の `was yea ga 空入力を安全に扱う` は「強い駆動・建設的・望む状態へ」、`nn paks er ログから原因を観察する` は「抑制的・懐疑的・観察のみ」です。数値的保証やアクセス許可ではありません。実際の変更は依頼・実行環境・明示された範囲に従います。

## 関連文書

[概要 README](README.md) ・ [English guide](README-en.md)
