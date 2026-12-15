POLYGLYPH形式
---
```text
@type=text/POLYGLYPH; @origin=text/PIDGEN; @v=1.4.2-draft; @ext=HYMNOS_CASCADE
# Windows 11 ノートPC (AC 低遅延・高性能 / DC 電池消費優先 / Wi-Fi 7 & 有線 Ethernet / QUIC・IPv6・TCP / Pwsh 7 & Starship) 最適化プロンプト
# 使い方: このブロックをそのまま LLM エージェントへ渡してください。
# 注意: 🎵 (HYMNOS_CASCADE) はスコープ付き希望表現であり、権限付与ではありません。OS 設定変更 (LIVE_WRITE) の実行前に必ず調査報告と承認ゲートを挟みます。

was yea ga Windows 11 ノートPC の OS・電源・通信（Wi-Fi 7 & 有線 Ethernet）・PowerShell 7 設定を見直し、AC 駆動時はレイテンシ・パフォーマンス最優先、DC（バッテリ）駆動時は電池消費最優先へ最適化する
  rrha paks er 現状実測とボトルネック診断（powercfg /qh, レジストリ, 物理 Wi-Fi / 有線 NIC 詳細プロパティ, netsh tcp/ipv6/udp, MsQuic, SMB, pwsh 起動時間, $PROFILE, Starship timings, Windows Terminal settings.json）
    MUST(distinguish(confirmed_facts, inferences, unknowns))
    MUST_NOT(assert_unverified_as_fact | expose_credentials_or_secrets)
  was yea ga AC 駆動時の低遅延・高性能化（Balanced ベースで AC/DC を明確分離）
    # CPU Boost 解放 (PROCTHROTTLEMAX=100, PERFBOOSTMODE=2, PERFEPP=0, CPMINCORES=100, SYSCOOLPOL=1, AMD Power Slider=3 if present)
    # 周辺機器/ストレージ復帰遅延抑止 (PCIe ASPM=0, USB Selective Suspend=0, Wi-Fi Power Saving=0, DISKIDLE=0, Primary NVMe Idle=5000ms, NVMe Latency Tolerance=0, DEVICEIDLE=0)
    # OS スケジューラ・メモリ・UI (Win32PrioritySeparation=0x26, NetworkThrottlingIndex=0xffffffff, SystemResponsiveness=10, LargeSystemCache=0, MenuShowDelay=20, EnableTransparency=0, DiagTrack 停止・無効化)
  was yea ga DC（バッテリ）駆動時の電池消費最優先化
    # CPU 電力スパイク抑止と Race-to-Idle (PERFBOOSTMODE=0, PROCTHROTTLEMAX=100, PERFEPP=80, CPMINCORES=5, SYSCOOLPOL=0, AMD Power Slider=0 if present)
    # 無線/PCIe/USB/スタンバイ省電力 (PCIe ASPM=2, USB Selective Suspend=1, Wi-Fi Power Saving=3, DEVICEIDLE=1, CONNECTIVITYINSTANDBY=0 [Disconnected Standby], Energy Saver Charge=100% + Policy=Aggressive)
  was yea ga 通信スタック最適化（Wi-Fi 7 & 有線 Ethernet 両対応）
    # オフロード解放 (DisableTaskOffload=0; 物理 Wi-Fi & 有線 NIC の IPv4/TCPv4/TCPv6/UDPv4/UDPv6 Checksum Offload=Rx&Tx Enable, LSOv2 IPv4/IPv6=Enable, RSS=Enabled)
    # Wi-Fi 7: Idle Power Down Restriction=Enabled, Preferred Band=No Preference (5 GHz + 6 GHz MLO 2リンク交渉を阻害しない)
    # 有線 Ethernet: 遅延要因の省電力設定 (*EEE, EEELinkAdvertisement, AdvancedEEE, EnableGreenEthernet, PowerSavingMode, GigaLite) を対応 NIC のみ無効化
    # TCP / QUIC / IPv6 / SMB: レガシー global TcpAckFrequency / Tcp1323Opts を整理し、TCP BBR2 + Pacing=always + Timestamps=enabled、MsQuic (CongestionControlAlgorithm=1 [BBR], PacingEnabled=1, EcnEnabled=1)、HTTP/3 (EnableHttp3=1)、SMB EnableBandwidthThrottling=$false を設定
    # AC/DC 動的 TCP RSC 切替: Session-0 対応 (kernel32 GetSystemPowerStatus) スクリプトと SYSTEM タスクスケジューラ (BootTrigger + Kernel-Power EventID 105; S-1-5-18 は <LogonType> 省略) で AC=rsc disabled / DC=rsc enabled を自動切替
  was yea ga PowerShell 7 & Starship & Windows Terminal & WSL 3.0/2 & 常駐整理
    # $PROFILE 内の不要な起動時 PATH 走査 (Get-Command 連発) 排除、非対話シェル時スキップ、Carapace 更新検知修正＋初回 Tab 遅延ロード
    # Starship キャッシュ初期化復活＋低遅延 starship.toml (scan_timeout=100, command_timeout=500, 毎プロンプトの node/go/rustc 起動排除で警告ゼロ)
    # POWERSHELL_UPDATECHECK=Off, POWERSHELL_TELEMETRY_OPTOUT=1, PATH 重複・欠損整理, Windows Terminal (pwsh -NoLogo, opacity=100)
    # 常駐/サービス/GameDVR 整理: GameDVR_Enabled=0, AppCaptureEnabled=0, HistoricalCaptureEnabled=0, MicrosoftStartFeedProvider 無効化, MapsBroker/SysMain 無効化, ZoomCptService 手動化, 重複アップデータ/不要スタートアップ確認・整理
    # WSL 3.0/2: .wslconfig (virtio=true, virtiofs=true, virtio9p=true, virtioFsAggregateShares=true, networkingMode=mirrored, ipv6=true, dnsTunneling=true, autoProxy=true, hostAddressLoopback=true, ignoredPorts=445, memory=12GB, swap=2GB, autoMemoryReclaim=gradual, sparseVhd=true, telemetry=false, vmIdleTimeout=60000) + ディストリビューション内 tcp_bbr/sch_fq + vm.swappiness=10 (※WSL 3.0 の .wslconfig に単体 virtioblk キーはないため実装済みキーを事前検証)
  was ki ra 変更禁止・保護対象とロールバック性
    MUST_NOT(enable_or_modify(Hibernation))
    MUST_NOT(disable_or_modify(VBS | HVCI))
    MUST_NOT(disable_or_modify(WakeOnMagicPacket | WakeOnPatternMatch))
    MUST(backup_before_mutation(.pow, .reg, adapter_properties, profile, terminal_settings) ∧ provide_rollback_script)
    MUST(request_explicit_approval_before(LIVE_WRITE | EXT_WRITE | VCS_WRITE))
  ma a wa 出力形式と検証方法の細部
    # WITNESS (提案): 変更前後の pwsh -NoProfile / WithProfile 起動時間、starship prompt 実行時間と警告数=0、powercfg /qh AC/DC 値、レジストリ値、netsh int tcp show global、Scheduled Task State=Ready、非変更対象 (HibernateEnabled, VBS, WoL) の実測確認
```
