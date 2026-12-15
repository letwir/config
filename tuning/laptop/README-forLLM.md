@meta=text/POLYGLYPH×SIGMA/1
@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true
@authority=SIGMA/1+routed-LRF-only;PG=representation-only
@decode_failure=STOP;unknown=preserve;action=blocked;ask=true

# tuning/laptop/ — Windows 11 Laptop AC-Latency / DC-Battery / Wi-Fi 7 & Wired Ethernet / Pwsh 7 Bundle

📚=README.md(en),README-ja.md(ja),README-cn.md(zh-cn),prompt.md(reusable PG prompt); 本書=LLM-only tech nav≠authority≠execution_grant.
🎯=Win11 Modern Standby(S0ix) laptop tuning: AC⇒low_latency∧high_perf; DC⇒battery_efficiency; NIC=physical Wi-Fi(incl Wi-Fi 7 MLO)+Wired Ethernet; shell=pwsh 7+Starship fast startup.
🔑: live apply/uninstall=LIVE_WRITE∧Administrator(UAC); `-DryRun`/`-WhatIf`=RO_LOCAL(no elevation); MUST(explicit current-task approval before LIVE_WRITE); MUST_NOT(hardcode usernames|credentials|SSIDs|MACs|IPs|machine paths).

## Files
- `Install.ps1`: idempotent backup-aware installer; params=`-InstallDir` (default `%ProgramData%\WinLaptopTuning`), `-BackupDir` (default `%ProgramData%\WinLaptopTuning\backup`), `-AdapterName <string[]>`, `-IncludeUserTweaks` (UI+GameDVR+MicrosoftStartFeedProvider+pwsh env), `-IncludeStarshipConfig`, `-IncludeWslConfig`, `-IncludeExtraServiceCleanup` (`MapsBroker`/`SysMain` Disabled, `ZoomCptService` Manual), `-SkipDiagTrack`, `-SkipWifi`, `-SkipEthernet`, `-SkipNetwork`, `-DryRun` (`-WhatIf`).
- `Uninstall.ps1`: restores `.pow`/`.reg`/`adapter-props-before.json`/TCP/SMB/`DiagTrack`/optional HKCU+GameDVR+StartFeed+Starship+`.wslconfig`+extra services from `$BackupDir`; unregisters `\WinLaptopTuning-SyncAcDcNet`; removes `$InstallDir\sync-acdc-net.ps1`.
- `sync-acdc-net.ps1`: Session-0 safe `kernel32.dll` `GetSystemPowerStatus` P/Invoke (no WinForms/CIM/user profile); `ACLineStatus==1`⇒`netsh.exe int tcp set global rsc=disabled`; `ACLineStatus==0`⇒`netsh.exe int tcp set global rsc=enabled`; unknown⇒warn∧noop.
- `starship.toml`: `scan_timeout=100`, `command_timeout=500`, `add_newline=false`, explicit `format`, `[python]` venv-only (`detect_extensions=[]`, `detect_files=[]`, `detect_folders=[]`) ⇒ zero per-prompt `node`/`go`/`rustc` spawns.
- `.wslconfig`: portable WSL 3.0/2 config (`memory=12GB`, `swap=2GB`, `networkingMode=mirrored`, `dnsTunneling=true`, `autoProxy=true`, `firewall=true`, `ipv6=true`, `virtio=true`, `virtiofs=true`, `virtio9p=true`, `hostFileSystemAccess=true`, `hardwarePerformanceCounters=true`, `telemetry=false`, `vmIdleTimeout=60000`, `[experimental]` `autoMemoryReclaim=gradual`, `sparseVhd=true`, `hostAddressLoopback=true`, `bestEffortDnsParsing=true`, `virtioFsAggregateShares=true`, `ignoredPorts=445`); note WSL 3.0.5.0 has no standalone `virtioblk` key (VHDX uses `hv_storvsc`).
- `wsl-sysctl-setup.sh`: POSIX script for WSL2 distros (`root`) writing `/etc/modules-load.d/99-wsl-tuning.conf` (`tcp_bbr`, `sch_fq`) and `/etc/sysctl.d/99-wsl-tuning.conf` (`net.core.default_qdisc=fq`, `net.ipv4.tcp_congestion_control=bbr`, `net.ipv4.tcp_fastopen=3`, `vm.swappiness=10`, `vm.vfs_cache_pressure=50`, `vm.dirty_ratio=15`, `vm.dirty_background_ratio=5`).

## Exact System Targets & Invariants
1. **Power (`powercfg`, Balanced `381b4222-f694-41f0-9685-ff5bb260df2e`)**:
   - AC: `PROCTHROTTLEMAX=100`, `PROCTHROTTLEMIN=5`, `PERFEPP/1/2=0`, `PERFBOOSTMODE=2`, `CPMINCORES=100`, `SYSCOOLPOL=1`, optional AMD Slider(`c763b4ec-0e50-4b6b-9bed-2b92a6ee884e`/`7ec1751b-60ed-4588-afb5-9819d3d77d90`)=`3`, `PCIE_ASPM=0`, `USB_SUSPEND=0`, `WIFI=0`, `DISKIDLE=0`, `NVME_IDLE=5000`, `NVME_LAT=0`, `NVME_NOPPME=1`, `DEVICEIDLE=0`, `CONNECTIVITYINSTANDBY=1`, `ES_CHARGE=0`, `ES_POLICY=0`.
   - DC: `PROCTHROTTLEMAX=100`, `PROCTHROTTLEMIN=5`, `PERFEPP/1/2=80`, `PERFBOOSTMODE=0`, `CPMINCORES=5`, `SYSCOOLPOL=0`, optional AMD Slider=`0`, `PCIE_ASPM=2`, `USB_SUSPEND=1`, `WIFI=3`, `DISKIDLE=60`, `NVME_IDLE=200`, `NVME_LAT=10`, `NVME_NOPPME=0`, `DEVICEIDLE=1`, `CONNECTIVITYINSTANDBY=0`, `ES_CHARGE=100`, `ES_POLICY=1`.
   - Unsupported vendor GUIDs⇒skip gracefully.
2. **HKLM OS / Service**:
   - `HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl\Win32PrioritySeparation=0x26` (DWord)
   - `HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile`: `NetworkThrottlingIndex=0xffffffff`, `SystemResponsiveness=10` (DWord)
   - `HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\LargeSystemCache=0` (DWord)
   - `DiagTrack`: Stop+Disable unless `-SkipDiagTrack`.
3. **Network (TCP / IPv6 / QUIC / SMB / Physical Wi-Fi & Wired Ethernet)**:
   - `HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters`: `DisableTaskOffload=0`; remove legacy global `TcpAckFrequency`, `Tcp1323Opts` if present.
   - `netsh.exe int tcp set global pacingprofile=always timestamps=enabled` (complements `BBR2`+`ECN`).
   - `HKLM:\SYSTEM\CurrentControlSet\Services\MsQuic\Parameters`: `CongestionControlAlgorithm=1` (BBR), `PacingEnabled=1`, `EcnEnabled=1` (all DWord).
   - `HKLM:\SYSTEM\CurrentControlSet\Services\HTTP\Parameters`: `EnableHttp3=1` (DWord).
   - `Set-SmbClientConfiguration -EnableBandwidthThrottling $false -Force`.
   - Physical NIC auto-detection: `HardwareInterface -eq $true`, exclude virtual/Hyper-V/WSL/Tailscale/Bluetooth/Loopback/NotPresent; apply only keywords valid on each NIC:
     - Both Wi-Fi & Ethernet: `*IPChecksumOffloadIPv4=3`, `*TCPChecksumOffloadIPv4=3`, `*TCPChecksumOffloadIPv6=3`, `*UDPChecksumOffloadIPv4=3`, `*UDPChecksumOffloadIPv6=3`, `*LsoV2IPv4=1`, `*LsoV2IPv6=1`, `*RSS=1`.
     - Wi-Fi only: `*IdleRestriction=1`, `StaPreferredBand=1` (`No Preference` for 5 GHz+6 GHz MLO).
     - Wired Ethernet only: `*EEE=0`, `EEELinkAdvertisement=0`, `AdvancedEEE=0`, `EnableGreenEthernet=0`, `PowerSavingMode=0`, `GigaLite=0`.
   - Restart ONLY modified adapters.
4. **Scheduled Task (`\WinLaptopTuning-SyncAcDcNet`)**:
   - Task 1.4 XML: `BootTrigger` + `EventTrigger` (`System` log, `Microsoft-Windows-Kernel-Power`, `EventID=105`); `<Principal id="System"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal>` (🧱 MUST_NOT include `<LogonType>` with `S-1-5-18`, otherwise `Register-ScheduledTask` fails with `(6,91):LogonType:ServiceAccount`); `DisallowStartIfOnBatteries=false`, `StopIfGoingOnBatteries=false`.
5. **🧱 Hard Non-Change Invariants**:
   - MUST_NOT(enable|modify Hibernation `HibernateEnabled`).
   - MUST_NOT(disable|modify VBS `EnableVirtualizationBasedSecurity` ∨ HVCI `HypervisorEnforcedCodeIntegrity`).
   - MUST_NOT(disable|modify `*WakeOnMagicPacket` ∨ `*WakeOnPattern`).
   - MUST(backup before mutation ∧ preserve existing pre-change backups on re-run).

## Verification Commands
```powershell
foreach ($f in 'Install.ps1','Uninstall.ps1','sync-acdc-net.ps1') {
    $t = $null; $e = $null
    [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PWD $f), [ref]$t, [ref]$e) | Out-Null
    if ($e.Count -gt 0) { throw "$f parse errors: $($e.Count)" }
}
pwsh.exe -NoProfile -File .\Install.ps1 -DryRun
```
Post-apply reboot required for full `HKLM` kernel/network registry effect.
