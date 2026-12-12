# .harness を使う

## ナニコレ？

`.harness` は Pi と Gemini CLI が共有リソースを参照するための置き場です。人向け案内と LLM 向け規則を分けています。詳しくは [日本語版](README-ja.md) / [English guide](README-en.md)。

## 使い方

Windows は `./INSTALL-HARNESS.ps1 -DryRun` で確認後 `./INSTALL-HARNESS.ps1`、macOS/Linux は `./INSTALL-HARNESS.sh --dry-run` の後 `./INSTALL-HARNESS.sh` を実行します。テスト先は PowerShell `-HomePath 'C:\temp\harness home'` またはシェル `--home '/tmp/harness home'` で指定できます。既存物との競合は上書きされません。

Pi のリクエスト例: `was yea ga 空入力を安全に扱う`。3スロットは drive（`was`: 強い駆動・定性的な rigor）、stance（`yea`: 建設的）、telos（`ga`: 現状から望む状態へ）です。🎵表現は任意の希望であり許可ではありません。呼び出し側が Pi または agy と利用可能なモデル・推論レベルを選ぶポリシーです。agy は Pi の機能ではなく別の呼び出し経路です。Gemini CLI は `.gemini/GEMINI.md` 経由で共通指示を参照します。

## 概要

- インストーラーは Pi の `~/.pi/agent` と Gemini CLI の `~/.gemini` に共有リソースへのリンクを作ります。
- Pi の組み込み `/compact [instructions]` は手動圧縮コマンドです。`/compress [instructions]` は `~/.pi/agent/extensions/polyglyph-compaction.ts` が登録する別名で、extension の導入・変更後は `/reload` で再読込します。自動圧縮は第3のトリガーで、3経路とも同じ `session_before_compact` hook を通ります。共有リンクの作成だけでは extension は有効になりません。上記 dry-run はインストーラー専用で、圧縮の dry-run ではありません。
- LLM 間の指示・返信には人向けの任意例とは別に、必須の standalone HYMNOS triad を各メッセージ1行使います。POLYGLYPH v1.4.2-draft は表現形式、SIGMA/1 は意味契約の枠です。いずれも権限を与えません。

## 詳細

リンクはインストーラーの場所から解決され、実行時の作業ディレクトリに依存しません。Pi と Gemini のリンクは機能を同一化せず、アクセス制御も変更しません。対象ホーム・競合・利用する拡張機能を確認してください。詳細は[日本語ガイド](README-ja.md)および[English guide](README-en.md)を参照してください。
