#requires -Version 7.0
<# Portable Windows laptop tuning. Run in elevated 64-bit pwsh; never self-elevates.
   Backups are first-write-wins. On failure, use Uninstall.ps1 with the same paths.
   Adapter restarts interrupt connectivity. No hibernation, VBS/HVCI or wake changes.
   Optional user tweaks apply to the invoking user's HKCU, not every user.
   BackupDir contains machine-specific runtime snapshots: keep it private/local.
   InstallDir must be a trusted local directory (including its parent directories).
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string]$InstallDir = "$env:ProgramData\WinLaptopTuning",
    [string]$BackupDir = "$env:ProgramData\WinLaptopTuning\backup",
    [string[]]$AdapterName,
    [switch]$IncludeUserTweaks,
    [switch]$IncludeStarshipConfig,
    [switch]$IncludeWslConfig,
    [switch]$IncludeExtraServiceCleanup,
    [switch]$SkipDiagTrack,
    [switch]$SkipWifi,
    [switch]$SkipEthernet,
    [switch]$SkipNetwork,
    [switch]$DryRun
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# These exits precede privilege checks, native calls, module imports and all writes.
if ($DryRun) {
    Write-Output "DryRun: backup to '$BackupDir'; tune Balanced AC/DC and named system registry values."
    Write-Output "Network=$(-not $SkipNetwork); WiFi=$(-not $SkipWifi); Ethernet=$(-not $SkipEthernet); DiagTrack=$(-not $SkipDiagTrack)."
    Write-Output "UserTweaks=$IncludeUserTweaks (includes GameDVR/StartFeed); Starship=$IncludeStarshipConfig; WslConfig=$IncludeWslConfig; ExtraServiceCleanup=$IncludeExtraServiceCleanup; install helper/task in '$InstallDir'."
    Write-Output 'No administrator privileges required; no files, services, adapters, tasks or OS settings changed.'
    return
}
if (-not $PSCmdlet.ShouldProcess('Local computer', 'Back up original state and install laptop tuning')) { return }
if (-not $IsWindows -or -not [Environment]::Is64BitProcess) { throw 'Use 64-bit PowerShell 7 on Windows.' }
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Administrator privileges required (except -DryRun/-WhatIf).' }
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
$BackupDir = [IO.Path]::GetFullPath($BackupDir)
if ($InstallDir.StartsWith('\\') -or $BackupDir.StartsWith('\\') -or $InstallDir.Contains('"')) { throw 'Use trusted local paths without quotation marks.' }
$balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
$regExe = Join-Path $env:SystemRoot 'System32\reg.exe'
$netsh = Join-Path $env:SystemRoot 'System32\netsh.exe'
$syncSource = Join-Path $PSScriptRoot 'sync-acdc-net.ps1'
$starshipSource = Join-Path $PSScriptRoot 'starship.toml'
$wslSource = Join-Path $PSScriptRoot '.wslconfig'
$pwsh = (Get-Command pwsh.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
if (-not $SkipNetwork -and -not (Test-Path -LiteralPath $syncSource -PathType Leaf)) { throw 'Missing sync-acdc-net.ps1.' }
if ($IncludeStarshipConfig -and -not (Test-Path -LiteralPath $starshipSource -PathType Leaf)) { throw 'Missing starship.toml.' }
if ($IncludeWslConfig -and -not (Test-Path -LiteralPath $wslSource -PathType Leaf)) { throw 'Missing bundled .wslconfig.' }

function Invoke-NativeChecked {
    param([string]$File, [string[]]$Arguments)
    $output = & $File @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "$File failed ($LASTEXITCODE), arguments '$($Arguments -join ' ')': $output" }
    $output
}
function Save-State {
    param([string]$Name, [object]$State)
    $path = Join-Path $BackupDir $Name
    if (Test-Path -LiteralPath $path) { throw "Refusing to overwrite baseline: $path" }
    # A partial serialization must never look like a complete baseline on a retry.
    $temp = "$path.$([guid]::NewGuid()).tmp"
    try { $State | Export-Clixml -LiteralPath $temp -Encoding utf8; Move-Item -LiteralPath $temp -Destination $path }
    finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp } }
}
function Open-RegistryHive {
    param([string]$Hive)
    if ($Hive -eq 'HKLM') { return [Microsoft.Win32.Registry]::LocalMachine }
    if ($Hive -eq 'HKCU') { return [Microsoft.Win32.Registry]::CurrentUser }
    throw "Unsupported registry hive: $Hive"
}
function Get-RegistrySnapshot {
    param([object[]]$Entries)
    foreach ($entry in $Entries) {
        $key = (Open-RegistryHive $entry.Hive).OpenSubKey($entry.Key)
        try {
            $present = $null -ne $key -and $key.GetValueNames() -contains $entry.Name
            [pscustomobject]@{
                Hive = $entry.Hive; Key = $entry.Key; Name = $entry.Name; Present = $present
                Kind = if ($present) { [string]$key.GetValueKind($entry.Name) } else { $null }
                Value = if ($present) { $key.GetValue($entry.Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null }
            }
        }
        finally { if ($null -ne $key) { $key.Dispose() } }
    }
}
function Export-RegistryKeys {
    param([object[]]$Entries)
    foreach ($group in ($Entries | Group-Object { "$($_.Hive)\$($_.Key)" })) {
        $entry = $group.Group[0]
        $name = ($group.Name -replace '[^a-zA-Z0-9.-]', '_') + '.reg'
        $file = Join-Path $BackupDir $name
        if (Test-Path -LiteralPath $file) { continue }
        $key = (Open-RegistryHive $entry.Hive).OpenSubKey($entry.Key)
        if ($null -eq $key) { continue } # Absence is recorded exactly in CLIXML.
        $key.Dispose()
        Invoke-NativeChecked $regExe @('export', $group.Name, $file) | Out-Null
        if ((Get-Item -LiteralPath $file).Length -eq 0) { throw "Empty registry export: $file" }
    }
}
function Set-RegistryEntries {
    param([object[]]$Entries)
    foreach ($entry in $Entries) {
        $key = (Open-RegistryHive $entry.Hive).CreateSubKey($entry.Key, $true)
        try {
            if ($entry.Kind -eq 'Delete') { $key.DeleteValue($entry.Name, $false) }
            else { $key.SetValue($entry.Name, $entry.Value, [Microsoft.Win32.RegistryValueKind]$entry.Kind) }
        }
        finally { $key.Dispose() }
    }
}
function Get-AdapterKind {
    param([object]$Adapter)
    if (-not $Adapter.HardwareInterface -or $Adapter.Virtual -or [string]$Adapter.Status -eq 'NotPresent') { return $null }
    if ("$($Adapter.Name) $($Adapter.InterfaceDescription)" -match '(?i)Hyper-V|vEthernet|WSL|Tailscale|Bluetooth|Loopback|Virtual|VPN') { return $null }
    $typeProperty = $Adapter.PSObject.Properties['ifType']
    if ($null -eq $typeProperty) { $typeProperty = $Adapter.PSObject.Properties['InterfaceType'] }
    if ($null -ne $typeProperty) {
        if ([int]$typeProperty.Value -eq 71) { return 'WiFi' }
        if ([int]$typeProperty.Value -eq 6) { return 'Ethernet' }
    }
    $medium = [string]$Adapter.NdisPhysicalMedium
    if ($medium -in @('9', '1', 'Native802_11', 'WirelessLan')) { return 'WiFi' }
    if ($medium -in @('14', '802_3')) { return 'Ethernet' }
    return $null
}
function Get-AdapterTargets {
    param([string]$Kind)
    $targets = [ordered]@{
        '*IPChecksumOffloadIPv4' = '3'; '*TCPChecksumOffloadIPv4' = '3'; '*TCPChecksumOffloadIPv6' = '3'
        '*UDPChecksumOffloadIPv4' = '3'; '*UDPChecksumOffloadIPv6' = '3'
        '*LsoV2IPv4' = '1'; '*LsoV2IPv6' = '1'; '*RSS' = '1'
    }
    if ($Kind -eq 'WiFi') { $targets['*IdleRestriction'] = '1'; $targets['StaPreferredBand'] = '1' }
    elseif ($Kind -eq 'Ethernet') {
        foreach ($name in @('*EEE', 'EEELinkAdvertisement', 'AdvancedEEE', 'EnableGreenEthernet', 'PowerSavingMode', 'GigaLite')) { $targets[$name] = '0' }
    }
    else { throw "Unknown adapter kind: $Kind" }
    return $targets
}

$systemEntries = @(
    @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Control\PriorityControl'; Name='Win32PrioritySeparation'; Kind='DWord'; Value=0x26 }
    @{ Hive='HKLM'; Key='SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'; Name='NetworkThrottlingIndex'; Kind='DWord'; Value=-1 }
    @{ Hive='HKLM'; Key='SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'; Name='SystemResponsiveness'; Kind='DWord'; Value=10 }
    @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; Name='LargeSystemCache'; Kind='DWord'; Value=0 }
)
$networkEntries = @(
    @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'; Name='DisableTaskOffload'; Kind='DWord'; Value=0 }
    @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'; Name='TcpAckFrequency'; Kind='Delete'; Value=$null }
    @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'; Name='Tcp1323Opts'; Kind='Delete'; Value=$null }
    foreach ($name in @('CongestionControlAlgorithm', 'PacingEnabled', 'EcnEnabled')) {
        @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\MsQuic\Parameters'; Name=$name; Kind='DWord'; Value=1 }
    }
    @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\HTTP\Parameters'; Name='EnableHttp3'; Kind='DWord'; Value=1 }
)
$userEntries = @(
    @{ Hive='HKCU'; Key='Control Panel\Desktop'; Name='MenuShowDelay'; Kind='String'; Value='100' }
    @{ Hive='HKCU'; Key='Control Panel\Desktop\WindowMetrics'; Name='MinAnimate'; Kind='String'; Value='0' }
)
New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
$systemPath = Join-Path $BackupDir 'system-state.clixml'
if (-not (Test-Path -LiteralPath $systemPath)) {
    $activeText = (Invoke-NativeChecked $powercfg @('/getactivescheme')) -join "`n"
    $active = [regex]::Match($activeText, '(?i)[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}').Value
    if (-not $active) { throw 'Cannot identify active power scheme.' }
    foreach ($plan in @(@{ File='balanced-before.pow'; Guid=$balanced }, @{ File='active-before.pow'; Guid=$active })) {
        $path = Join-Path $BackupDir $plan.File
        if (-not (Test-Path -LiteralPath $path)) { Invoke-NativeChecked $powercfg @('/export', $path, $plan.Guid) | Out-Null }
        if ((Get-Item -LiteralPath $path).Length -eq 0) { throw "Empty power backup: $path" }
    }
    Export-RegistryKeys $systemEntries
    Save-State 'system-state.clixml' ([pscustomobject]@{ Version=1; ActiveScheme=$active; Registry=@(Get-RegistrySnapshot $systemEntries) })
}
$systemState = Import-Clixml -LiteralPath $systemPath
if ($systemState.Version -ne 1) { throw 'Unsupported system baseline version.' }
foreach ($name in @('balanced-before.pow', 'active-before.pow')) {
    $file = Join-Path $BackupDir $name
    if (-not (Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -eq 0) { throw "Missing/empty baseline: $file" }
}

# Discover and stage NIC changes BEFORE any system mutation, including service/power changes.
$adapterChanges = [Collections.Generic.List[object]]::new()
if (-not $SkipNetwork) {
    $task = @(Get-ScheduledTask -TaskPath '\' | Where-Object TaskName -eq 'WinLaptopTuning-SyncAcDcNet')
    $networkPath = Join-Path $BackupDir 'network-state.clixml'
    if (-not (Test-Path -LiteralPath $networkPath)) {
        if ($task.Count) { throw 'Task name already exists without our baseline. Refusing to take ownership.' }
        $destination = Join-Path $InstallDir 'sync-acdc-net.ps1'
        if (Test-Path -LiteralPath $destination) { throw 'Helper already exists without our baseline. Choose an unused InstallDir.' }
        $dump = (Invoke-NativeChecked $netsh @('int', 'tcp', 'dump')) -join "`n"
        $tcp = @{}
        foreach ($name in @('pacingprofile', 'timestamps', 'rsc')) {
            $match = [regex]::Match($dump, '(?im)\b' + $name + '\s*=\s*([a-z0-9]+)')
            if (-not $match.Success) { throw "Cannot capture original TCP $name from netsh dump; no tuning performed." }
            $tcp[$name] = $match.Groups[1].Value
        }
        Export-RegistryKeys $networkEntries
        Save-State 'network-state.clixml' ([pscustomobject]@{
            Version=1; InstallDir=$InstallDir; Tcp=$tcp
            SmbBandwidthThrottling=[bool](Get-SmbClientConfiguration).EnableBandwidthThrottling
            Registry=@(Get-RegistrySnapshot $networkEntries)
        })
    }
    $networkState = Import-Clixml -LiteralPath $networkPath
    if ($networkState.Version -ne 1 -or $networkState.InstallDir -ne $InstallDir) { throw 'Network baseline belongs to a different InstallDir/version.' }
    $adapters = @(Get-NetAdapter -IncludeHidden | Where-Object { $null -ne (Get-AdapterKind $_) })
    if ($AdapterName) {
        foreach ($name in $AdapterName) {
            if (@($adapters | Where-Object Name -eq $name).Count -ne 1) { throw "No unique eligible physical adapter named '$name'." }
        }
        $adapters = @($adapters | Where-Object { $AdapterName -contains $_.Name })
    }
    $snapshotPath = Join-Path $BackupDir 'adapter-props-before.json'
    $snapshots = @()
    if (Test-Path -LiteralPath $snapshotPath) { $snapshots = @(Get-Content -LiteralPath $snapshotPath -Raw | ConvertFrom-Json) }
    $newSnapshots = [Collections.Generic.List[object]]::new()
    foreach ($adapter in $adapters) {
        $kind = Get-AdapterKind $adapter
        if (($kind -eq 'WiFi' -and $SkipWifi) -or ($kind -eq 'Ethernet' -and $SkipEthernet)) { continue }
        $properties = @(Get-NetAdapterAdvancedProperty -Name ([WildcardPattern]::Escape($adapter.Name)) -AllProperties -IncludeHidden)
        $targets = Get-AdapterTargets $kind
        foreach ($keyword in $targets.Keys) {
            $matches = @($properties | Where-Object RegistryKeyword -eq $keyword)
            if ($matches.Count -ne 1 -or @($matches[0].ValidRegistryValues) -notcontains $targets[$keyword]) {
                Write-Warning "Skipping unsupported keyword/value '$keyword=$($targets[$keyword])' on '$($adapter.Name)'."
                continue
            }
            $property = $matches[0]
            $guid = [string]$adapter.InterfaceGuid
            if (@($snapshots | Where-Object { $_.InterfaceGuid -eq $guid -and $_.RegistryKeyword -eq $keyword }).Count -eq 0) {
                $newSnapshots.Add([pscustomobject]@{
                    InterfaceGuid=$guid; AdapterName=$adapter.Name; Kind=$kind
                    RegistryKeyword=$keyword; RegistryValue=@($property.RegistryValue)
                })
            }
            if ((@($property.RegistryValue) -join ',') -ne $targets[$keyword]) {
                $adapterChanges.Add([pscustomobject]@{ Adapter=$adapter; Property=$property; Value=$targets[$keyword] })
            }
        }
    }
    # Append only previously unseen (interface GUID, keyword) baselines; originals never change.
    if ($newSnapshots.Count -gt 0 -or -not (Test-Path -LiteralPath $snapshotPath)) {
        $temp = "$snapshotPath.$([guid]::NewGuid()).tmp"
        try {
            ConvertTo-Json -InputObject @($snapshots + $newSnapshots.ToArray()) -Depth 8 | Set-Content -LiteralPath $temp -Encoding utf8
            Move-Item -LiteralPath $temp -Destination $snapshotPath -Force
        }
        finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp } }
    }
}
if (-not $SkipDiagTrack) {
    $path = Join-Path $BackupDir 'diagtrack-state.clixml'
    if (-not (Test-Path -LiteralPath $path)) {
        $service = Get-Service -Name DiagTrack -ErrorAction SilentlyContinue
        $entries = @(
            @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\DiagTrack'; Name='Start' }
            @{ Hive='HKLM'; Key='SYSTEM\CurrentControlSet\Services\DiagTrack'; Name='DelayedAutoStart' }
        )
        Export-RegistryKeys $entries
        Save-State 'diagtrack-state.clixml' ([pscustomobject]@{ Version=1; Exists=($null -ne $service); WasRunning=($null -ne $service -and $service.Status -eq 'Running'); Registry=@(Get-RegistrySnapshot $entries) })
    }
}
$userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
if ($IncludeUserTweaks) {
    $path = Join-Path $BackupDir 'user-state.clixml'
    if (-not (Test-Path -LiteralPath $path)) {
        Export-RegistryKeys $userEntries
        Save-State 'user-state.clixml' ([pscustomobject]@{ Version=1; UserSid=$userSid; Registry=@(Get-RegistrySnapshot $userEntries) })
    }
    if ((Import-Clixml -LiteralPath $path).UserSid -ne $userSid) { throw 'User baseline belongs to another Windows user.' }
}
if ($IncludeUserTweaks) {
    # Separate baseline keeps backups made by earlier script versions usable.
    $userExtraEntries = @(
        @{ Hive='HKCU'; Key='System\GameConfigStore'; Name='GameDVR_Enabled'; Kind='DWord'; Value=0 }
        @{ Hive='HKCU'; Key='Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='AppCaptureEnabled'; Kind='DWord'; Value=0 }
        @{ Hive='HKCU'; Key='Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='HistoricalCaptureEnabled'; Kind='DWord'; Value=0 }
        @{ Hive='HKCU'; Key='Software\Microsoft\Windows\CurrentVersion\Explorer\FeedProviders\MicrosoftStartFeedProvider'; Name='State'; Kind='DWord'; Value=1 }
    )
    $feedKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FeedProviders\MicrosoftStartFeedProvider'
    $path = Join-Path $BackupDir 'user-extra-state.clixml'
    if (-not (Test-Path -LiteralPath $path)) {
        $entries = @($userExtraEntries | Where-Object { $_.Name -ne 'State' -or (Test-Path -LiteralPath $feedKey) })
        Export-RegistryKeys $entries
        Save-State 'user-extra-state.clixml' ([pscustomobject]@{ Version=1; UserSid=$userSid; Registry=@(Get-RegistrySnapshot $entries) })
    }
    $userExtraState = Import-Clixml -LiteralPath $path
    if ($userExtraState.Version -ne 1 -or $userExtraState.UserSid -ne $userSid) { throw 'Extra user baseline belongs to a different user/version.' }
    # Never change a value absent from the first-run baseline on a later retry.
    $userExtraEntries = @($userExtraEntries | Where-Object {
        $entry = $_
        @($userExtraState.Registry | Where-Object { $_.Hive -eq $entry.Hive -and $_.Key -eq $entry.Key -and $_.Name -eq $entry.Name }).Count -eq 1
    })
}
if ($IncludeExtraServiceCleanup) {
    foreach ($name in @('MapsBroker', 'SysMain', 'ZoomCptService')) {
        $file = "extra-service-$name-state.clixml"
        $path = Join-Path $BackupDir $file
        $service = Get-Service -Name $name -ErrorAction SilentlyContinue -ErrorVariable serviceErrors
        if (@($serviceErrors | Where-Object { $_.FullyQualifiedErrorId -notlike 'NoServiceFoundForGivenName*' }).Count) { throw "Cannot inspect service '$name': $serviceErrors" }
        if (-not (Test-Path -LiteralPath $path)) {
            if ($null -ne $service -and [string]$service.Status -notin @('Running', 'Stopped')) { throw "Service '$name' must be running or stopped before tuning." }
            $entries = @(
                @{ Hive='HKLM'; Key="SYSTEM\CurrentControlSet\Services\$name"; Name='Start' }
                @{ Hive='HKLM'; Key="SYSTEM\CurrentControlSet\Services\$name"; Name='DelayedAutoStart' }
            )
            $registry = @(Get-RegistrySnapshot $entries)
            if ($null -ne $service -and (-not $registry[0].Present -or [int]$registry[0].Value -notin @(2, 3, 4))) { throw "Invalid startup value for '$name'." }
            Export-RegistryKeys $entries
            Save-State $file ([pscustomobject]@{ Version=1; Name=$name; Exists=($null -ne $service); WasRunning=($null -ne $service -and $service.Status -eq 'Running'); Registry=$registry })
        }
        $state = Import-Clixml -LiteralPath $path
        if ($state.Version -ne 1 -or $state.Name -ne $name) { throw "Invalid extra service baseline: $file" }
        if ($state.Exists -and $null -eq $service) { throw "Reconnect saved service '$name' before tuning." }
    }
}
if ($IncludeWslConfig) {
    $wslPath = [IO.Path]::GetFullPath((Join-Path $HOME '.wslconfig'))
    if ($wslPath -eq [IO.Path]::GetFullPath($wslSource)) { throw 'WSL destination cannot be the source template.' }
    $path = Join-Path $BackupDir 'wsl-state.clixml'
    $copy = Join-Path $BackupDir '.wslconfig.bak'
    if (-not (Test-Path -LiteralPath $path)) {
        if ((Test-Path -LiteralPath $wslPath) -and -not (Test-Path -LiteralPath $wslPath -PathType Leaf)) { throw 'WSL destination must be a file.' }
        $existed = Test-Path -LiteralPath $wslPath -PathType Leaf
        if ($existed -and -not (Test-Path -LiteralPath $copy)) { Copy-Item -LiteralPath $wslPath -Destination $copy }
        Save-State 'wsl-state.clixml' ([pscustomobject]@{ Version=1; UserSid=$userSid; Path=$wslPath; Existed=$existed })
    }
    $wslState = Import-Clixml -LiteralPath $path
    if ($wslState.Version -ne 1 -or $wslState.UserSid -ne $userSid -or $wslState.Path -ne $wslPath) { throw 'WSL baseline belongs to a different user/path/version.' }
    if ($wslState.Existed -and -not (Test-Path -LiteralPath $copy -PathType Leaf)) { throw 'Missing original .wslconfig backup.' }
}
if ($IncludeStarshipConfig) {
    $starshipPath = if ($env:STARSHIP_CONFIG) { $env:STARSHIP_CONFIG } elseif ($env:XDG_CONFIG_HOME) { Join-Path $env:XDG_CONFIG_HOME 'starship.toml' } else { Join-Path $HOME '.config\starship.toml' }
    $starshipPath = [IO.Path]::GetFullPath($starshipPath)
    if ($starshipPath -eq [IO.Path]::GetFullPath($starshipSource)) { throw 'Starship destination cannot be the source template.' }
    $path = Join-Path $BackupDir 'starship-state.clixml'
    if (-not (Test-Path -LiteralPath $path)) {
        $existed = Test-Path -LiteralPath $starshipPath -PathType Leaf
        $copy = Join-Path $BackupDir 'starship-before.toml'
        if ($existed -and -not (Test-Path -LiteralPath $copy)) { Copy-Item -LiteralPath $starshipPath -Destination $copy }
        Save-State 'starship-state.clixml' ([pscustomobject]@{ Version=1; UserSid=$userSid; Path=$starshipPath; Existed=$existed })
    }
    $starshipState = Import-Clixml -LiteralPath $path
    if ($starshipState.UserSid -ne $userSid -or $starshipState.Path -ne $starshipPath) { throw 'Starship baseline belongs to a different user/path.' }
}

# All required baselines now exist. Only supported power settings are written.
$processor = '54533251-82be-4824-96c1-47b60b740d00'
$disk = '0012ee47-9041-4b5d-9b77-535fba8b1442'
$none = 'fea3413e-7e05-4911-9a71-700331f1c294'
$energySaver = 'de830923-a562-41af-a086-e3a2c6bad2da'
$settings = @(
    @{ Sub=$processor; Id='bc5038f7-23e0-4960-96da-33abaf5935ec'; AC=100; DC=100; Name='PROCTHROTTLEMAX' }
    @{ Sub=$processor; Id='893dee8e-2bef-41e0-89c6-b55d0929964c'; AC=5; DC=5; Name='PROCTHROTTLEMIN' }
    @{ Sub=$processor; Id='36687f9e-e3a5-4dbf-b1dc-15eb381c6863'; AC=0; DC=80; Name='PERFEPP' }
    @{ Sub=$processor; Id='36687f9e-e3a5-4dbf-b1dc-15eb381c6864'; AC=0; DC=80; Name='PERFEPP1' }
    @{ Sub=$processor; Id='36687f9e-e3a5-4dbf-b1dc-15eb381c6865'; AC=0; DC=80; Name='PERFEPP2' }
    @{ Sub=$processor; Id='be337238-0d82-4146-a960-4f3749d470c7'; AC=2; DC=0; Name='PERFBOOSTMODE' }
    @{ Sub=$processor; Id='0cc5b647-c1df-4637-891a-dec35c318583'; AC=100; DC=5; Name='CPMINCORES' }
    @{ Sub=$processor; Id='94d3a615-a899-4ac5-ae2b-e4d8f634367f'; AC=1; DC=0; Name='SYSCOOLPOL' }
    @{ Sub='c763b4ec-0e50-4b6b-9bed-2b92a6ee884e'; Id='7ec1751b-60ed-4588-afb5-9819d3d77d90'; AC=3; DC=0; Name='AMD_SLIDER' }
    @{ Sub='501a4d13-42af-4429-9fd1-a8218c268e20'; Id='ee12f906-d277-404b-b6da-e5fa1a576df5'; AC=0; DC=2; Name='PCIE_ASPM' }
    @{ Sub='2a737441-1930-4402-8d77-b2bebba308a3'; Id='48e6b7a6-50f5-4782-a5d4-53bb8f07e226'; AC=0; DC=1; Name='USB_SUSPEND' }
    @{ Sub='19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'; Id='12bbebe6-58d6-4636-95bb-3217ef867c1a'; AC=0; DC=3; Name='WIFI' }
    @{ Sub=$disk; Id='6738e2c4-e8a5-4a42-b16a-e040e769756e'; AC=0; DC=60; Name='DISKIDLE' }
    @{ Sub=$disk; Id='d639518a-e56d-4345-8af2-b9f32fb26109'; AC=5000; DC=200; Name='NVME_IDLE' }
    @{ Sub=$disk; Id='fc95af4d-40e7-4b6d-835a-56d131dbc80e'; AC=0; DC=10; Name='NVME_LAT' }
    @{ Sub=$disk; Id='fc7372b6-ab2d-43ee-8797-15e9841f2cca'; AC=1; DC=0; Name='NVME_NOPPME' }
    @{ Sub=$none; Id='4faab71a-92e5-4726-b531-224559672d19'; AC=0; DC=1; Name='DEVICEIDLE' }
    @{ Sub=$none; Id='f15576e8-98b7-4186-b944-eafa664402d9'; AC=1; DC=0; Name='CONNECTIVITYINSTANDBY' }
    @{ Sub=$energySaver; Id='e69653ca-cf7f-4f05-aa73-cb833fa90ad4'; AC=0; DC=100; Name='ES_CHARGE' }
    @{ Sub=$energySaver; Id='5c5bb349-ad29-4ee2-9d0b-2b25270f7a81'; AC=0; DC=1; Name='ES_POLICY' }
)
$availablePower = (Invoke-NativeChecked $powercfg @('/qh', $balanced)) -join "`n"
foreach ($setting in $settings) {
    if ($setting.Name -eq 'WIFI' -and ($SkipWifi -or $SkipNetwork)) { continue }
    if ($availablePower -notmatch [regex]::Escape($setting.Id)) { Write-Warning "Skipping unsupported power setting $($setting.Name)."; continue }
    Invoke-NativeChecked $powercfg @('/setacvalueindex', $balanced, $setting.Sub, $setting.Id, [string]$setting.AC) | Out-Null
    Invoke-NativeChecked $powercfg @('/setdcvalueindex', $balanced, $setting.Sub, $setting.Id, [string]$setting.DC) | Out-Null
}
Invoke-NativeChecked $powercfg @('/setactive', $balanced) | Out-Null
Set-RegistryEntries $systemEntries
if (-not $SkipDiagTrack -and (Import-Clixml -LiteralPath (Join-Path $BackupDir 'diagtrack-state.clixml')).Exists) {
    Stop-Service -Name DiagTrack
    Set-Service -Name DiagTrack -StartupType Disabled
}
if (-not $SkipNetwork) {
    Set-RegistryEntries $networkEntries
    $modified = @{}
    foreach ($change in $adapterChanges) {
        Set-NetAdapterAdvancedProperty -InputObject $change.Property -RegistryValue $change.Value -NoRestart
        $modified[[string]$change.Adapter.InterfaceGuid] = $change.Adapter
    }
    foreach ($adapter in $modified.Values) { Restart-NetAdapter -InputObject $adapter -Confirm:$false }
    Invoke-NativeChecked $netsh @('int', 'tcp', 'set', 'global', 'pacingprofile=always', 'timestamps=enabled') | Out-Null
    Set-SmbClientConfiguration -EnableBandwidthThrottling $false -Force

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    # SYSTEM executes this file: remove inherited user write access to the task payload.
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @('S-1-5-18', 'S-1-5-32-544')) {
        $rule = [Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]::new($sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
        $acl.AddAccessRule($rule)
    }
    $acl.SetOwner([Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))
    Set-Acl -LiteralPath $InstallDir -AclObject $acl
    $syncDestination = Join-Path $InstallDir 'sync-acdc-net.ps1'
    Copy-Item -LiteralPath $syncSource -Destination $syncDestination -Force
    $fileAcl = [Security.AccessControl.FileSecurity]::new()
    $fileAcl.SetAccessRuleProtection($false, $false)
    $fileAcl.SetOwner([Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))
    Set-Acl -LiteralPath $syncDestination -AclObject $fileAcl
    $commandXml = [Security.SecurityElement]::Escape($pwsh)
    $argumentsXml = [Security.SecurityElement]::Escape("-NoProfile -NonInteractive -WindowStyle Hidden -File `"$syncDestination`"")
    $subscriptionXml = [Security.SecurityElement]::Escape('<QueryList><Query Id="0" Path="System"><Select Path="System">*[System[Provider[@Name=''Microsoft-Windows-Kernel-Power''] and EventID=105]]</Select></Query></QueryList>')
    # Task Scheduler 1.4: SYSTEM principal intentionally has no LogonType element.
    $taskXml = @"
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <Triggers>
    <BootTrigger><Enabled>true</Enabled></BootTrigger>
    <EventTrigger><Enabled>true</Enabled><Subscription>$subscriptionXml</Subscription></EventTrigger>
  </Triggers>
  <Principals><Principal id="System"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>Queue</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <StartWhenAvailable>true</StartWhenAvailable><ExecutionTimeLimit>PT1M</ExecutionTimeLimit>
  </Settings>
  <Actions Context="System"><Exec><Command>$commandXml</Command><Arguments>$argumentsXml</Arguments></Exec></Actions>
</Task>
"@
    Register-ScheduledTask -TaskPath '\' -TaskName 'WinLaptopTuning-SyncAcDcNet' -Xml $taskXml -Force | Out-Null
    Invoke-NativeChecked $pwsh @('-NoProfile', '-NonInteractive', '-File', $syncDestination) | Out-Null
}
if ($IncludeUserTweaks) {
    Set-RegistryEntries $userEntries
    Set-RegistryEntries @($userExtraEntries | Where-Object { $_.Name -ne 'State' -or (Test-Path -LiteralPath $feedKey) })
}
if ($IncludeExtraServiceCleanup) {
    foreach ($name in @('MapsBroker', 'SysMain', 'ZoomCptService')) {
        $state = Import-Clixml -LiteralPath (Join-Path $BackupDir "extra-service-$name-state.clixml")
        if (-not $state.Exists) { continue }
        Stop-Service -Name $name
        $startup = if ($name -eq 'ZoomCptService') { 'Manual' } else { 'Disabled' }
        Set-Service -Name $name -StartupType $startup
    }
}
if ($IncludeWslConfig) { Copy-Item -LiteralPath $wslSource -Destination $wslPath -Force }
if ($IncludeStarshipConfig) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $starshipPath) -Force | Out-Null
    Copy-Item -LiteralPath $starshipSource -Destination $starshipPath -Force
}
Write-Output "Tuning installed. Original baselines preserved in '$BackupDir'. Reboot for all settings to take effect."
