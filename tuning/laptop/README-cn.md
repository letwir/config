# Windows 11 笔记本性能与续航调优 (`tuning/laptop/`)

[English](README.md) | [日本語](README-ja.md) | [简体中文](README-cn.md) | [LLM 参考 (POLYGLYPH)](README-forLLM.md) | [提示词 (POLYGLYPH)](prompt.md)

> **隐私与可移植性：** 所有脚本均在运行时动态解析系统路径、`pwsh.exe` 及物理 Wi-Fi / 有线以太网适配器，不包含任何个人用户名、凭据、SSID、MAC 地址或特定机器路径。

面向 Windows 11 笔记本的可备份、可回滚一键调优合集，兼顾 **插电（AC）低延迟与最高性能**、**电池（DC）长续航**、**Wi-Fi 7（5 GHz + 6 GHz MLO）与有线以太网**、**QUIC / IPv6 / TCP BBR2** 以及 **PowerShell 7 + Starship 快速启动**。

## 包含文件

- `Install.ps1` — 幂等、带自动备份的安装脚本（支持 `-DryRun` / `-WhatIf` 无需管理员权限预览）。
- `Uninstall.ps1` — 从备份恢复电源计划、注册表、网卡高级属性、TCP/SMB、`DiagTrack` 及可选用户/Starship 配置，并移除计划任务。
- `sync-acdc-net.ps1` — 兼容 Session 0（`kernel32.dll` `GetSystemPowerStatus` P/Invoke）的 AC/DC 动态 TCP RSC 切换脚本（部署至 `$InstallDir`）。
- `starship.toml` — 低延迟、低功耗 Starship 配置（`scan_timeout = 100`，`command_timeout = 500`，避免每次提示符启动 `node`/`go`/`rustc`）。
- `.wslconfig` — 可移植 WSL 3.0 / WSL 2 配置（`virtiofs`、`networkingMode=mirrored`、IPv6、`autoMemoryReclaim=gradual`、`sparseVhd=true`、`ignoredPorts=445`）。
- `wsl-sysctl-setup.sh` — 用于 WSL2 发行版内开启 Linux `tcp_bbr` + `fq` 与低延迟 VM sysctl（`vm.swappiness=10`）的 POSIX 脚本。
- `README.md` / `README-ja.md` / `README-cn.md` — 多语言说明文档（英 / 日 / 简体中文）。
- `README-forLLM.md` — 面向 LLM 代理的 `POLYGLYPH×SIGMA/1` 技术参考。
- `prompt.md` — 可复用的 `POLYGLYPH` 提示词，用于在其他笔记本上请求同等诊断与调优。

## 运行前提

- Windows 11（支持 Modern Standby S0ix 笔记本；兼容 AMD 与 Intel 平台，不支持的厂商 GUID 会自动跳过）。
- PowerShell 7 (`pwsh.exe`)。
- 实际应用与回滚需管理员权限（`-DryRun` 无需提权）。

## 使用方法

### 1. 变更前预览（无需管理员权限）

```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```

### 2. 一键应用（管理员 PowerShell 7）

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -IncludeUserTweaks -IncludeStarshipConfig -IncludeWslConfig -IncludeExtraServiceCleanup
```

常用参数：

| 参数 | 说明 |
| :--- | :--- |
| `-DryRun` / `-WhatIf` | 仅预览操作，不修改系统。 |
| `-InstallDir <path>` | `sync-acdc-net.ps1` 的部署目录（默认：`%ProgramData%\WinLaptopTuning`）。 |
| `-BackupDir <path>` | `.pow` / `.reg` / 网卡属性快照保存目录（默认：`%ProgramData%\WinLaptopTuning\backup`）。 |
| `-AdapterName <names>` | 手动指定 Wi-Fi / 有线以太网适配器名称，覆盖自动检测。 |
| `-SkipWifi` / `-SkipEthernet` / `-SkipNetwork` | 分别跳过 Wi-Fi、有线以太网或全部网络调优。 |
| `-SkipDiagTrack` | 保持 `DiagTrack` 遥测服务不变。 |
| `-IncludeUserTweaks` | 应用 `HKCU` 界面延迟优化（`MenuShowDelay=20`、`EnableTransparency=0`）、禁用 GameDVR（`GameDVR_Enabled=0`、`AppCaptureEnabled=0`、`HistoricalCaptureEnabled=0`）与 `MicrosoftStartFeedProvider`，并设置 `POWERSHELL_UPDATECHECK=Off` / `POWERSHELL_TELEMETRY_OPTOUT=1`。 |
| `-IncludeStarshipConfig` | 备份后将低延迟 `starship.toml` 安装至 `$HOME\.config\starship.toml`。 |
| `-IncludeWslConfig` | 备份后将 `.wslconfig` 安装至 `$HOME\.wslconfig`（安装后执行 `wsl --shutdown` 生效；可在发行版内以 root 执行 `wsl-sysctl-setup.sh`）。 |
| `-IncludeExtraServiceCleanup` | 停止并禁用 `MapsBroker` 与 `SysMain`，如已安装 `ZoomCptService` 则设为 `Manual`（支持通过 `Uninstall.ps1` 恢复）。 |

> 安装完成后请重启 Windows，使所有 `HKLM` 内核及网络注册表项完全生效。

### 3. 回滚 / 卸载（管理员 PowerShell 7）

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1
```

## 调优内容概览

### 电源计划（基于“平衡” `381b4222-f694-41f0-9685-ff5bb260df2e`）

| 项目 | AC（低延迟 / 高性能） | DC（电池续航优先） |
| :--- | :--- | :--- |
| 最大 / 最小处理器状态 | `100%` / `5%`（解除睿频限制） | `100%` / `5%`（Race-to-Idle） |
| 处理器睿频模式 | `2`（激进） | `0`（禁用，避免功耗尖峰） |
| EPP（`PERFEPP` / `1` / `2`） | `0`（性能优先） | `80`（能效优先） |
| 核心停放最小核心数 | `100%`（全部保持唤醒） | `5%`（深度停放空闲核） |
| 系统散热方式 | `1`（主动） | `0`（被动） |
| AMD Power Slider（支持时） | `3`（最佳性能） | `0`（节电模式） |
| PCIe ASPM | `0`（关闭） | `2`（最大省电） |
| USB 选择性暂停 | `0`（禁用） | `1`（启用） |
| 无线适配器节能模式 | `0`（最高性能） | `3`（最大节能） |
| 硬盘空闲 / Primary NVMe 空闲 / 延迟容忍 | `0秒` / `5000ms` / `0ms` | `60秒` / `200ms` / `10ms` |
| 设备空闲策略 | `0`（性能） | `1`（节能） |
| 待机网络连接 | `1`（启用） | `0`（禁用：Disconnected Standby） |
| 节能模式触发电量 / 策略 | `0%` / `0` | `100%` / `1`（激进） |

### Windows OS、Wi-Fi 7 与有线以太网、QUIC、IPv6、TCP 及计划任务

- **系统调度 / 内存 / 遥测**：`Win32PrioritySeparation = 0x26`、`NetworkThrottlingIndex = 0xffffffff`、`SystemResponsiveness = 10`、`LargeSystemCache = 0`，可选停止并禁用 `DiagTrack`。
- **TCP / IPv6 / QUIC / SMB**：`DisableTaskOffload = 0`，移除过时的全局 `TcpAckFrequency` / `Tcp1323Opts`，启用 `netsh int tcp` `pacingprofile=always` 与 `timestamps=enabled`（配合 `BBR2` + `ECN`），配置 `MsQuic\Parameters`（`CongestionControlAlgorithm = 1` [BBR]、`PacingEnabled = 1`、`EcnEnabled = 1`）、`HTTP\Parameters\EnableHttp3 = 1`，以及 `Set-SmbClientConfiguration -EnableBandwidthThrottling $false`。
- **物理网卡（Wi-Fi 7 与有线以太网）**：
  - 通用：启用 IPv4/TCPv4/TCPv6/UDPv4/UDPv6 校验和卸载（`Rx & Tx Enable`）、`LSOv2 (IPv4/IPv6)`（`Enable`）、`RSS`（`Enabled`）。
  - Wi-Fi（支持时）：`Idle Power Down Restriction = Enabled`、`Preferred Band = No Preference`（便于 5 GHz + 6 GHz MLO 双链路协商）。
  - 有线以太网（支持时）：关闭易引起延迟抖动的节能项（`*EEE`、`EEELinkAdvertisement`、`AdvancedEEE`、`EnableGreenEthernet`、`PowerSavingMode`、`GigaLite` = `0`）。
- **AC/DC 动态 TCP RSC 计划任务（`\WinLaptopTuning-SyncAcDcNet`）**：以 `SYSTEM` 身份在开机及 `Microsoft-Windows-Kernel-Power` Event ID `105`（电源切换）时自动执行 `sync-acdc-net.ps1`：
  - **AC 插电**：`netsh int tcp set global rsc=disabled`（Wi-Fi 7 与有线均保持最低包延迟）。
  - **DC 电池**：`netsh int tcp set global rsc=enabled`（合并接收包以减少 CPU 唤醒和耗电）。
- **WSL 3.0 / WSL 2（`.wslconfig` + `wsl-sysctl-setup.sh`）**：
  - `.wslconfig`：启用 `virtio=true`、`virtiofs=true`、`virtio9p=true`、`virtioFsAggregateShares=true`（将 `/mnt/*` 从旧 `9p` 升级为 VirtioFS；注：WSL 3.0 无独立 `virtioblk` 键，VHDX 走 `hv_storvsc`）、`networkingMode=mirrored`（原生 IPv6 直通 + `dnsTunneling=true` + `autoProxy=true` + `hostAddressLoopback=true` + `ignoredPorts=445`）、`memory=12GB`、`swap=2GB`、`autoMemoryReclaim=gradual`、`sparseVhd=true`、`telemetry=false`、`vmIdleTimeout=60000`。
  - WSL2 内部（`sudo sh ./wsl-sysctl-setup.sh`）：自动加载 `tcp_bbr` + `sch_fq`，配置 `net.core.default_qdisc=fq`、`net.ipv4.tcp_congestion_control=bbr`、`net.ipv4.tcp_fastopen=3`、`vm.swappiness=10`、`vm.vfs_cache_pressure=50`。

## 明确保持不变的项目

- **休眠 (`HibernateEnabled`)**：不启用、不修改。
- **安全特性（VBS / 内存完整性 HVCI）**：保持原状，不禁用。
- **网络唤醒（WoL / WoWLAN）**：`*WakeOnMagicPacket` 与 `*WakeOnPattern` 保持不变。

## 语法与演练校验

```powershell
foreach ($file in 'Install.ps1', 'Uninstall.ps1', 'sync-acdc-net.ps1') {
    $tokens = $null; $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PWD $file), [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors.Count -gt 0) { throw "$file 存在 $($errors.Count) 个语法错误。" }
}
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```
