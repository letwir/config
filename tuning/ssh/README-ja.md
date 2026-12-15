# Windows OpenSSH PQC チューニング (`tuning/ssh/`)

[English](README.md) | [日本語](README-ja.md) | [简体中文](README-cn.md) | [LLM 向け (POLYGLYPH)](README-forLLM.md)

> **プライバシーと移植性:** パスや導入コンポーネントは実行時に解決します。個人のユーザー名、ホスト名、Tailnet ドメイン、ドライブ文字、IP アドレス、鍵フィンガープリント、秘密情報は記載しません。

Windows 標準 OpenSSH サーバーと Git for Windows OpenSSH クライアントを意図的に分離する、バックアップ・復元対応の構成です。専用ポートでハイブリッド耐量子鍵交換（PQC）を有効にしつつ、既存の SSH データと Windows 標準 OpenSSH を保護します。

## 同梱ファイル

- `Install.ps1` — クライアント、サーバー、または両方を選べるプレビュー対応インストーラー。
- `Uninstall.ps1` — 保存済み設定を復元し、管理対象のファイアウォール規則を削除。
- `ssh_config.202612.snippet` — 移植可能なクライアント設定例。
- `sshd_config.202612.snippet` — サーバー設定例。グローバル指示は `Match` より前に配置します。
- `README.md` / `README-ja.md` / `README-cn.md` — 人向けガイド、`README-forLLM.md` — 簡潔な技術リファレンス。

## アーキテクチャ

- **サーバー:** Win32-OpenSSH `10.4.0.0p1-Preview`。Microsoft 署名済み MSI（SHA-256 `788d8643464a01eb63640a2fd746f9ed23d106b5a901a35f88dc8cd40e446ac9`）を使用します。`mlkem768x25519-sha256` を有効にし、**TCP ポート 90** で待ち受けます。これにより WSL が既に使用するポート 22 との競合を避けます。
- **クライアント:** Git for Windows OpenSSH `10.6p1` を対話 SSH と Git に使用。ネイティブ既定値で PQC KEX `mlkem768x25519-sha256` とホスト鍵 `ssh-mldsa44-ed25519` を利用します。
- クライアント設定は `chacha20-poly1305@openssh.com`、次に `aes128-gcm@openssh.com`、その後互換性用候補の順にします。`KexAlgorithms`、`HostKeyAlgorithms`、`PubkeyAcceptedAlgorithms` は**固定しません**。OpenSSH 10.x のネイティブ既定値は進化し、対応時には PQC/ML-DSA を交渉するため、明示指定は新しい既定値を抑制したり異なるバージョン間の交渉を壊したりする恐れがあります。
- Windows Terminal の SSH プロファイル、および PowerShell 7 / 5.1 の `ssh`、`scp`、`sftp`、鍵ユーティリティを Git for Windows OpenSSH に結び付けられます。Git の `core.sshCommand` も同じクライアントに設定できます。

## パラメーター

`Install.ps1`:

| パラメーター | 意味 |
| --- | --- |
| `-Mode All|Client|Server` | 両方（既定）、クライアントのみ、サーバーのみ。 |
| `-Port 90` | サーバー待受・ファイアウォールのポート（既定 90）。 |
| `-FirewallProfile Private` | サーバー用プロファイル（既定 `Private`）。 |
| `-MsiVersion` / `-MsiUrl` / `-MsiSha256` | サーバーパッケージのバージョン、URL、期待 SHA-256。 |
| `-GitSshPath` | クライアント結合に使う Git for Windows `ssh.exe` のパス。 |
| `-SkipMsiInstall` | サーバー MSI をインストールしない。 |
| `-SkipWindowsTerminal` | Windows Terminal 設定を変更しない。 |
| `-SkipPowerShellProfile` | PowerShell 7 / 5.1 のプロファイル別名を変更しない。 |
| `-SkipGitConfig` | Git のグローバル `core.sshCommand` を変更しない。 |
| `-BackupDir <path>` | バックアップ先（既定 `$USERPROFILE\.ssh\tuning-backup`）。 |
| `-DryRun` | ファイルや OS 設定を変更せず、モードとポートを表示。昇格不要。 |

`Uninstall.ps1` は `-Mode All|Client|Server`、`-Port 90`、`-BackupDir <path>`、`-DryRun` を受け付けます。サーバー操作には管理者 PowerShell が必要です。両スクリプトは `SupportsShouldProcess` による `-WhatIf` に対応します。

## プレビュー、適用、復元

PowerShell 7 で `tuning/ssh/` から実行します。プレビューは昇格不要です。

```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -Mode All -DryRun
pwsh.exe -NoProfile -File .\Install.ps1 -Mode Client -WhatIf
```

クライアントのみの適用は通常権限で実行できます。サーバー／両方は管理者 PowerShell で実行します（サーバー処理は Microsoft Authenticode 署名と MSI ハッシュを検証）。

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode Client
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode All -Port 90 -FirewallProfile Private
```

復元（`All` または `Server` は管理者権限が必要）:

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1 -Mode All -Port 90
```

バックアップは初回状態を保持し、再実行で元の復元点を上書きしません。

## 明示的に保護する項目

- `C:\Windows\System32\OpenSSH\` は置換・削除しません。Git for Windows クライアントへの結合は明示的かつ復元可能です。
- WSL の既存ポート 22 は変更せず、Windows サーバーはポート 90 を使用します。
- 既存の `authorized_keys` とホスト鍵は保持します。アンインストールはバックアップがあれば初期設定を戻し、鍵ファイルを削除しません。
- クライアント設定はフェンス付き管理ブロックを使い、ユーザー設定の他部分を維持します。

## 検証

秘密鍵の内容を表示せず、導入後に有効な設定とサービス状態を確認します。

```powershell
ssh -V
& $GitSshPath -Q kex | Select-String 'mlkem768x25519-sha256'
& $GitSshPath -Q key | Select-String 'ssh-mldsa44-ed25519'
Get-Service sshd
Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP-90' -ErrorAction SilentlyContinue
& 'C:\Program Files\OpenSSH\sshd.exe' -t -f "$env:ProgramData\ssh\sshd_config"
& 'C:\Program Files\OpenSSH\sshd.exe' -T -f "$env:ProgramData\ssh\sshd_config" | Select-String '^(port|kexalgorithms|ciphers) '
```

許可された接続先で `ssh -vv -p 90 <host>` を実行し、`mlkem768x25519-sha256` の交渉を確認できます。識別情報を含む詳細ログは公開しないでください。PowerShell パーサーでスクリプト構文を検証し、`Install.ps1 -DryRun` も再実行します。実接続はネットワークポリシーと相手側の対応状況に依存します。

## Cipher Benchmark（暗号スループット比較）

AMD Ryzen 7 7735HS で計測した OpenSSL 速度（MB/s、数値が大きいほど高速）。Linux ネイティブ OpenSSL 3.5.7 は AES-NI を検出。Git for Windows の MSYS2 OpenSSL 3.5.9 は CPUINFO 検出が N/A です。

| 環境 / 暗号 | 16B | 64B | 256B | 1KB | 8KB | 16KB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Linux AES-128-GCM | 38 | 214 | 744 | 1935 | 3135 | 3717 |
| Linux ChaCha20-Poly1305 | 245 | 552 | 1257 | 2309 | 2355 | 2328 |
| Git for Windows AES-128-GCM | 34 | 91 | 132 | 159 | 165 | 169 |
| Git for Windows ChaCha20-Poly1305 | 234 | 309 | 332 | 319 | 323 | 358 |

ひとことで言えば、**Windows（特に Git for Windows）では MSYS2 OpenSSL ビルドが AES-NI CPUINFO 検出なしのため、全パケットサイズで ChaCha20-Poly1305 が 2.0～6.9 倍高速です。AES-NI を使える Linux でも対話的な 16B～1KB 通信は ChaCha20-Poly1305 が 1.2～6.4 倍高速。一方、ネイティブ Linux の 8KB 以上の大容量転送だけは AES-128-GCM が 1.3～1.6 倍先行します。** このため `chacha20-poly1305@openssh.com` を第1優先、`aes128-gcm@openssh.com` を第2優先にしています。
