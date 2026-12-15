# Windows 11 Laptop Tuning (`tuning/laptop/`)

[English](README.md) | [日本語](README-ja.md) | [简体中文](README-cn.md) | [For LLM (POLYGLYPH)](README-forLLM.md) | [Prompt (POLYGLYPH)](prompt.md)

> **Privacy & Portability:** All scripts resolve system paths, PowerShell binaries, and physical Wi-Fi / wired Ethernet adapters dynamically at runtime. No usernames, credentials, SSIDs, MAC addresses, or machine-specific paths are hardcoded.

A backup-aware Windows 11 laptop tuning bundle optimized for **low latency and maximum performance on AC power**, **battery longevity on DC power**, **Wi-Fi 7 (MLO / 5 GHz + 6 GHz) & wired Ethernet**, **QUIC / IPv6 / TCP BBR2**, and **fast PowerShell 7 + Starship startup**.

## Included Files

- `Install.ps1` — Idempotent, backup-aware installer (supports `-DryRun` / `-WhatIf` preview without elevation).
- `Uninstall.ps1` — Restores power schemes, registry values, adapter properties, TCP/SMB settings, `DiagTrack`, and optional user/Starship backups; removes the scheduled task.
- `sync-acdc-net.ps1` — Session-0 safe (`kernel32.dll` `GetSystemPowerStatus` P/Invoke) helper deployed to `$InstallDir` to toggle TCP RSC dynamically on AC/DC switches.
- `starship.toml` — Low-latency, battery-friendly Starship config (`scan_timeout = 100`, `command_timeout = 500`, no per-prompt `node`/`go`/`rustc` spawns).
- `.wslconfig` — Portable WSL 3.0 / WSL 2 config (`virtiofs`, `networkingMode=mirrored`, IPv6, `autoMemoryReclaim=gradual`, `sparseVhd=true`, `ignoredPorts=445`).
- `wsl-sysctl-setup.sh` — POSIX script for WSL2 distros enabling Linux `tcp_bbr` + `fq` and low-latency VM sysctl (`vm.swappiness=10`).
- `README.md` / `README-ja.md` / `README-cn.md` — Human guides (EN / JA / ZH-CN).
- `README-forLLM.md` — `POLYGLYPH×SIGMA/1` reference for LLM agents.
- `prompt.md` — Reusable `POLYGLYPH` prompt to request this audit & tuning workflow on another laptop.

## Prerequisites

- Windows 11 (Modern Standby S0ix laptops supported; works on AMD and Intel platforms—vendor-specific power GUIDs such as AMD Power Slider are skipped gracefully when unsupported).
- PowerShell 7 (`pwsh.exe`).
- Administrator privileges for live apply/uninstall (`-DryRun` requires no elevation).

## Usage

### 1. Preview without changes (no elevation required)

```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```

### 2. Apply full tuning (elevated PowerShell 7)

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -IncludeUserTweaks -IncludeStarshipConfig -IncludeWslConfig -IncludeExtraServiceCleanup
```

Common optional flags:

| Flag | Description |
| :--- | :--- |
| `-DryRun` / `-WhatIf` | Preview all actions without modifying the system. |
| `-InstallDir <path>` | Deploy path for `sync-acdc-net.ps1` (default: `%ProgramData%\WinLaptopTuning`). |
| `-BackupDir <path>` | Backup path for `.pow`, `.reg`, and adapter snapshots (default: `%ProgramData%\WinLaptopTuning\backup`). |
| `-AdapterName <names>` | Explicit Wi-Fi / Ethernet adapter name(s) instead of auto-detecting physical NICs. |
| `-SkipWifi` / `-SkipEthernet` / `-SkipNetwork` | Skip Wi-Fi, wired Ethernet, or all network tuning. |
| `-SkipDiagTrack` | Keep the `DiagTrack` telemetry service unchanged. |
| `-IncludeUserTweaks` | Apply HKCU UI latency (`MenuShowDelay=20`, `EnableTransparency=0`), disable GameDVR (`GameDVR_Enabled=0`, `AppCaptureEnabled=0`, `HistoricalCaptureEnabled=0`) and `MicrosoftStartFeedProvider`, and set `POWERSHELL_UPDATECHECK=Off` / `POWERSHELL_TELEMETRY_OPTOUT=1`. |
| `-IncludeStarshipConfig` | Back up and install the low-latency `starship.toml` to `$HOME\.config\starship.toml`. |
| `-IncludeWslConfig` | Back up and install `.wslconfig` to `$HOME\.wslconfig` (run `wsl --shutdown` afterward; optionally run `wsl-sysctl-setup.sh` inside your distro as root). |
| `-IncludeExtraServiceCleanup` | Stop & disable `MapsBroker` and `SysMain`, and set `ZoomCptService` to `Manual` when installed (backed up for `Uninstall.ps1`). |

> Restart Windows after installation so all `HKLM` kernel and network registry changes take full effect.

### 3. Rollback / Uninstall (elevated PowerShell 7)

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1
```

## What It Optimizes

### Power Plan (Balanced `381b4222-f694-41f0-9685-ff5bb260df2e`)

| Setting | AC (Latency / Performance) | DC (Battery Priority) |
| :--- | :--- | :--- |
| Max / Min Processor State | `100%` / `5%` (Boost unlocked) | `100%` / `5%` (Race-to-Idle) |
| Processor Boost Mode | `2` (Aggressive) | `0` (Disabled — prevents power spikes) |
| EPP (`PERFEPP` / `1` / `2`) | `0` (Max performance) | `80` (Power efficiency) |
| Core Parking Min Cores | `100%` (Unparked) | `5%` (Deep parking) |
| System Cooling Policy | `1` (Active) | `0` (Passive) |
| AMD Power Slider (when present) | `3` (Best Performance) | `0` (Battery Saver) |
| PCIe ASPM | `0` (Off) | `2` (Max Power Savings) |
| USB Selective Suspend | `0` (Disabled) | `1` (Enabled) |
| Wireless Power Saving | `0` (Max Performance) | `3` (Max Power Savings) |
| Disk Idle / Primary NVMe Idle / Latency Tol. | `0s` / `5000ms` / `0ms` | `60s` / `200ms` / `10ms` |
| Device Idle Policy | `0` (Performance) | `1` (Power Savings) |
| Connected Standby Network | `1` (Enabled) | `0` (Disconnected Standby) |
| Energy Saver Threshold / Policy | `0%` / `0` | `100%` / `1` (Aggressive) |

### Windows OS, Wi-Fi 7 & Wired Ethernet, QUIC, IPv6, TCP & Scheduled Task

- **OS Scheduler / Memory / Telemetry**: `Win32PrioritySeparation = 0x26`, `NetworkThrottlingIndex = 0xffffffff`, `SystemResponsiveness = 10`, `LargeSystemCache = 0`, optional `DiagTrack` stop/disable.
- **TCP / IPv6 / QUIC / SMB**: `DisableTaskOffload = 0`, removes legacy global `TcpAckFrequency` / `Tcp1323Opts`, sets `netsh int tcp` `pacingprofile=always` & `timestamps=enabled` (complements `BBR2` + `ECN`), sets `MsQuic\Parameters` (`CongestionControlAlgorithm = 1` [BBR], `PacingEnabled = 1`, `EcnEnabled = 1`), `HTTP\Parameters\EnableHttp3 = 1`, and `Set-SmbClientConfiguration -EnableBandwidthThrottling $false`.
- **Physical NICs (Wi-Fi 7 & Wired Ethernet)**:
  - Both: IPv4/TCPv4/TCPv6/UDPv4/UDPv6 Checksum Offload (`Rx & Tx Enable`), `LSOv2 (IPv4/IPv6)` (`Enable`), `RSS` (`Enabled`).
  - Wi-Fi (when supported): `Idle Power Down Restriction = Enabled`, `Preferred Band = No Preference` (enables 5 GHz + 6 GHz MLO negotiation).
  - Wired Ethernet (when supported): disables latency-inducing EEE / Green Ethernet power-saving knobs (`*EEE`, `EEELinkAdvertisement`, `AdvancedEEE`, `EnableGreenEthernet`, `PowerSavingMode`, `GigaLite` = `0`).
- **AC/DC Dynamic TCP RSC Task (`\WinLaptopTuning-SyncAcDcNet`)**: Runs `sync-acdc-net.ps1` as `SYSTEM` on boot and on `Microsoft-Windows-Kernel-Power` Event ID `105` (AC/DC power change):
  - **AC**: `netsh int tcp set global rsc=disabled` (lowest packet latency on Wi-Fi 7 & Ethernet).
  - **DC**: `netsh int tcp set global rsc=enabled` (reduces CPU wakeups and battery draw).
- **WSL 3.0 / WSL 2 (`.wslconfig` + `wsl-sysctl-setup.sh`)**:
  - `.wslconfig`: enables `virtio=true`, `virtiofs=true`, `virtio9p=true`, `virtioFsAggregateShares=true` (replaces legacy 9p `/mnt/*` shares with VirtioFS; note WSL 3.0 has no standalone `virtioblk` key—VHDX uses `hv_storvsc`), `networkingMode=mirrored` with native IPv6 + `dnsTunneling=true` + `autoProxy=true` + `hostAddressLoopback=true` + `ignoredPorts=445`, `memory=12GB`, `swap=2GB`, `autoMemoryReclaim=gradual`, `sparseVhd=true`, `telemetry=false`, `vmIdleTimeout=60000`.
  - Inside WSL2 (`sudo sh ./wsl-sysctl-setup.sh`): loads `tcp_bbr` + `sch_fq` and configures `net.core.default_qdisc=fq`, `net.ipv4.tcp_congestion_control=bbr`, `net.ipv4.tcp_fastopen=3`, `vm.swappiness=10`, `vm.vfs_cache_pressure=50`.

## Explicitly Preserved (Never Modified)

- **Hibernation**: Never enabled or altered (`HibernateEnabled` untouched).
- **Security (VBS / HVCI)**: Virtualization-Based Security and Memory Integrity remain untouched.
- **Wake-on-LAN / Wake-on-WLAN**: `*WakeOnMagicPacket` and `*WakeOnPattern` remain untouched.

## Validation

```powershell
foreach ($file in 'Install.ps1', 'Uninstall.ps1', 'sync-acdc-net.ps1') {
    $tokens = $null; $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PWD $file), [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors.Count -gt 0) { throw "$file has $($errors.Count) parse error(s)." }
}
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```
