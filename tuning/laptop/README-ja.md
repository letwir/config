# Windows 11 ノートPC チューニング (`tuning/laptop/`)

[English](README.md) | [日本語](README-ja.md) | [简体中文](README-cn.md) | [LLM 向け (POLYGLYPH)](README-forLLM.md) | [プロンプト (POLYGLYPH)](prompt.md)

> **プライバシーと移植性:** スクリプトはパス・`pwsh.exe`・物理 Wi-Fi / 有線 Ethernet アダプタを実行時に自動解決します。ユーザー名・認証情報・SSID・MAC アドレス・固有パスは一切含みません。

Windows 11 ノートPC 向けに、**AC 駆動時の低レイテンシ・最高パフォーマンス**、**バッテリ駆動（DC）時の電池消費優先**、**Wi-Fi 7（5 GHz + 6 GHz MLO）および有線 Ethernet 最適化**、**QUIC / IPv6 / TCP BBR2**、および **PowerShell 7 + Starship の高速起動** をバックアップ付きで一括導入・復元できるバンドルです。

## 同梱ファイル

- `Install.ps1` — 冪等・バックアップ付きインストーラ（`-DryRun` / `-WhatIf` で非管理者プレビュー可能）。
- `Uninstall.ps1` — 電源プラン・レジストリ・NIC 詳細設定・TCP/SMB・`DiagTrack`・任意のユーザー/Starship 設定をバックアップから復元し、タスクスケジューラを削除します。
- `sync-acdc-net.ps1` — Session 0 対応（`kernel32.dll` `GetSystemPowerStatus` P/Invoke）の AC/DC 連動 TCP RSC 切替ヘルパー（`$InstallDir` へ配置）。
- `starship.toml` — 低遅延・省電力な Starship 設定（`scan_timeout = 100`、`command_timeout = 500`、毎プロンプトの `node`/`go`/`rustc` 起動を排除）。
- `.wslconfig` — ポータブル WSL 3.0 / WSL 2 設定（`virtiofs`, `networkingMode=mirrored`, IPv6, `autoMemoryReclaim=gradual`, `sparseVhd=true`, `ignoredPorts=445`）。
- `wsl-sysctl-setup.sh` — WSL2 ディストリビューション内で Linux `tcp_bbr` + `fq` と低遅延 VM sysctl（`vm.swappiness=10`）を設定する POSIX スクリプト。
- `README.md` / `README-ja.md` / `README-cn.md` — 人向けガイド（英 / 日 / 簡体中文）。
- `README-forLLM.md` — LLM エージェント向けの `POLYGLYPH×SIGMA/1` 技術リファレンス。
- `prompt.md` — 別のノートPC で同様の診断・最適化を依頼するための `POLYGLYPH` プロンプト。

## 前提条件

- Windows 11（Modern Standby S0ix ノートPC 対応。AMD / Intel 両対応で、未対応ベンダー GUID は安全にスキップします）。
- PowerShell 7 (`pwsh.exe`)。
- 実適用・アンインストールには管理者権限（`-DryRun` は権限不要）。

## 使い方

### 1. 変更前プレビュー（管理者権限不要）

```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```

### 2. 一括適用（管理者 PowerShell 7）

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -IncludeUserTweaks -IncludeStarshipConfig -IncludeWslConfig -IncludeExtraServiceCleanup
```

主なオプション:

| オプション | 説明 |
| :--- | :--- |
| `-DryRun` / `-WhatIf` | システムを変更せずに適用内容をプレビューします。 |
| `-InstallDir <path>` | `sync-acdc-net.ps1` の配置先（既定: `%ProgramData%\WinLaptopTuning`）。 |
| `-BackupDir <path>` | `.pow` / `.reg` / NIC スナップショットの保存先（既定: `%ProgramData%\WinLaptopTuning\backup`）。 |
| `-AdapterName <names>` | 自動検出の代わりに Wi-Fi / 有線 Ethernet アダプタ名を明示指定します。 |
| `-SkipWifi` / `-SkipEthernet` / `-SkipNetwork` | Wi-Fi・有線 Ethernet・通信設定全体を個別にスキップします。 |
| `-SkipDiagTrack` | `DiagTrack` テレメトリサービスを変更しません。 |
| `-IncludeUserTweaks` | `HKCU` の UI 遅延改善（`MenuShowDelay=20`, `EnableTransparency=0`）、GameDVR 無効化（`GameDVR_Enabled=0`, `AppCaptureEnabled=0`, `HistoricalCaptureEnabled=0`）、`MicrosoftStartFeedProvider` 無効化、`POWERSHELL_UPDATECHECK=Off` / `POWERSHELL_TELEMETRY_OPTOUT=1` を適用します。 |
| `-IncludeStarshipConfig` | 既存設定をバックアップした上で `$HOME\.config\starship.toml` に低遅延設定を配置します。 |
| `-IncludeWslConfig` | 既存設定をバックアップした上で `$HOME\.wslconfig` を配置します（反映には `wsl --shutdown` が必要。ディストリビューション内で `sudo sh ./wsl-sysctl-setup.sh` も実行可能）。 |
| `-IncludeExtraServiceCleanup` | `MapsBroker`・`SysMain` を停止・無効化し、導入済みの場合 `ZoomCptService` を `Manual` に変更します（`Uninstall.ps1` で復元可能）。 |

> `HKLM` のカーネル・ネットワーク系レジストリを完全に反映するため、適用後は Windows を再起動してください。

### 3. ロールバック / アンインストール（管理者 PowerShell 7）

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1
```

## 最適化の内容

### 電源プラン（`バランス` `381b4222-f694-41f0-9685-ff5bb260df2e` ベース）

| 項目 | AC（低レイテンシ・性能優先） | DC（電池消費優先） |
| :--- | :--- | :--- |
| 最大 / 最小プロセッサ状態 | `100%` / `5%`（Boost 解放） | `100%` / `5%`（Race-to-Idle） |
| プロセッサ Boost モード | `2`（アグレッシブ） | `0`（無効：電力スパイク抑止） |
| EPP（`PERFEPP` / `1` / `2`） | `0`（性能最優先） | `80`（省電力優先） |
| コア保留の最小コア数 | `100%`（常時アンパーク） | `5%`（積極的にパーク） |
| システム冷却ポリシー | `1`（アクティブ） | `0`（パッシブ） |
| AMD Power Slider（対応機のみ） | `3`（最高のパフォーマンス） | `0`（バッテリー節約モード） |
| PCIe ASPM | `0`（オフ） | `2`（最大限の省電力） |
| USB セレクティブサスペンド | `0`（無効） | `1`（有効） |
| ワイヤレス省電力モード | `0`（最大パフォーマンス） | `3`（省電力 高） |
| Disk Idle / Primary NVMe Idle / 遅延許容 | `0秒` / `5000ms` / `0ms` | `60秒` / `200ms` / `10ms` |
| デバイスアイドルポリシー | `0`（パフォーマンス） | `1`（省電力） |
| スタンバイ時ネットワーク接続 | `1`（有効） | `0`（無効：Disconnected Standby） |
| 省エネ機能 開始残量 / ポリシー | `0%` / `0` | `100%` / `1`（アグレッシブ） |

### Windows OS・Wi-Fi 7 ＆ 有線 Ethernet・QUIC・IPv6・TCP・タスクスケジューラ

- **OS スケジューラ / メモリ / テレメトリ**: `Win32PrioritySeparation = 0x26`、`NetworkThrottlingIndex = 0xffffffff`、`SystemResponsiveness = 10`、`LargeSystemCache = 0`、任意で `DiagTrack` 停止・無効化。
- **TCP / IPv6 / QUIC / SMB**: `DisableTaskOffload = 0`、レガシーなグローバル `TcpAckFrequency` / `Tcp1323Opts` 削除、`netsh int tcp` の `pacingprofile=always` & `timestamps=enabled`（`BBR2` + `ECN` と併用）、`MsQuic\Parameters`（`CongestionControlAlgorithm = 1` [BBR], `PacingEnabled = 1`, `EcnEnabled = 1`）、`HTTP\Parameters\EnableHttp3 = 1`、`Set-SmbClientConfiguration -EnableBandwidthThrottling $false`。
- **物理 NIC（Wi-Fi 7 および有線 Ethernet）**:
  - 共通: IPv4/TCPv4/TCPv6/UDPv4/UDPv6 Checksum Offload（`Rx & Tx Enable`）、`LSOv2 (IPv4/IPv6)`（`Enable`）、`RSS`（`Enabled`）。
  - Wi-Fi（対応機のみ）: `Idle Power Down Restriction = Enabled`、`Preferred Band = No Preference`（5 GHz + 6 GHz MLO 2リンク交渉を阻害しない設定）。
  - 有線 Ethernet（対応機のみ）: 遅延スパイクの原因になり得る省電力項目（`*EEE`, `EEELinkAdvertisement`, `AdvancedEEE`, `EnableGreenEthernet`, `PowerSavingMode`, `GigaLite`）を `0`（無効）に設定。
- **AC/DC 連動 TCP RSC 自動切替タスク（`\WinLaptopTuning-SyncAcDcNet`）**: `SYSTEM` 権限で起動時および `Microsoft-Windows-Kernel-Power` Event ID `105`（AC/DC 切替）発火時に `sync-acdc-net.ps1` を実行します。
  - **AC 時**: `netsh int tcp set global rsc=disabled`（Wi-Fi 7・有線ともに最小パケット遅延）。
  - **DC 時**: `netsh int tcp set global rsc=enabled`（受信パケット結合により CPU 復帰と電池消費を削減）。
- **WSL 3.0 / WSL 2（`.wslconfig` ＋ `wsl-sysctl-setup.sh`）**:
  - `.wslconfig`: `virtio=true`、`virtiofs=true`、`virtio9p=true`、`virtioFsAggregateShares=true`（`/mnt/*` を旧 `9p` から高速な VirtioFS へ移行。なお WSL 3.0 には単体 `virtioblk` キーはなく、VHDX は `hv_storvsc` 経由で動作）、`networkingMode=mirrored`（ネイティブ IPv6 直結＋`dnsTunneling=true`＋`autoProxy=true`＋`hostAddressLoopback=true`＋`ignoredPorts=445`）、`memory=12GB`、`swap=2GB`、`autoMemoryReclaim=gradual`、`sparseVhd=true`、`telemetry=false`、`vmIdleTimeout=60000`。
  - WSL2 内部（`sudo sh ./wsl-sysctl-setup.sh`）: `tcp_bbr`・`sch_fq` 自動ロード、`net.core.default_qdisc=fq`、`net.ipv4.tcp_congestion_control=bbr`、`net.ipv4.tcp_fastopen=3`、`vm.swappiness=10`、`vm.vfs_cache_pressure=50`。

## 明示的に変更しない項目（保護対象）

- **休止状態 (`HibernateEnabled`)**: 有効化・変更しません。
- **セキュリティ（VBS / メモリ整合性 HVCI）**: 無効化・変更しません。
- **Wake-on-LAN / Wake-on-WLAN**: `*WakeOnMagicPacket`・`*WakeOnPattern` は変更せず維持します。

## 構文・ドライラン検証

```powershell
foreach ($file in 'Install.ps1', 'Uninstall.ps1', 'sync-acdc-net.ps1') {
    $tokens = $null; $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PWD $file), [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors.Count -gt 0) { throw "$file に構文エラーが $($errors.Count) 件あります。" }
}
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```
