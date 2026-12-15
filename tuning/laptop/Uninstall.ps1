#requires -Version 7.0
<# Restore only named values and exact saved NIC values, never whole registry keys.
   Keep the first-run backup directory: this also supports recovery after partial install.
   Run as the original invoking user if optional HKCU/Starship backups exist.
   Reconnect saved physical adapters with their original drivers before rollback.
   No hibernation, VBS/HVCI or wake configuration is changed.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string]$BackupDir = "$env:ProgramData\WinLaptopTuning\backup",
    [string]$InstallDir = "$env:ProgramData\WinLaptopTuning",
    [switch]$DryRun
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($DryRun) {
    Write-Output "DryRun: stop/unregister owned task; remove '$InstallDir\sync-acdc-net.ps1'; restore saved power/registry/NIC/TCP/SMB/DiagTrack/user/Starship/WSL/GameDVR/StartFeed/extra-service state from '$BackupDir'."
    Write-Output 'No administrator privileges required; no OS or filesystem mutations.'
    return
}
if (-not $PSCmdlet.ShouldProcess('Local computer', 'Uninstall laptop tuning and restore original baselines')) { return }
if (-not $IsWindows -or -not [Environment]::Is64BitProcess) { throw 'Use 64-bit PowerShell 7 on Windows.' }
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Administrator privileges required (except -DryRun/-WhatIf).' }
$BackupDir = [IO.Path]::GetFullPath($BackupDir)
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
$powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
$netsh = Join-Path $env:SystemRoot 'System32\netsh.exe'
$balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
function Invoke-NativeChecked {
    param([string]$File, [string[]]$Arguments)
    $output = & $File @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "$File failed ($LASTEXITCODE), arguments '$($Arguments -join ' ')': $output" }
    $output
}
function Read-State {
    param([string]$Name)
    $path = Join-Path $BackupDir $Name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $state = Import-Clixml -LiteralPath $path
    if ($state.Version -ne 1) { throw "Unsupported baseline version in $Name." }
    return $state
}
function Restore-RegistryValues {
    param([object[]]$Entries)
    foreach ($entry in $Entries) {
        $hive = switch ($entry.Hive) {
            'HKLM' { [Microsoft.Win32.Registry]::LocalMachine }
            'HKCU' { [Microsoft.Win32.Registry]::CurrentUser }
            default { throw "Invalid registry hive $($entry.Hive)." }
        }
        $key = $hive.OpenSubKey($entry.Key, $true)
        if ($null -eq $key -and -not $entry.Present) { continue }
        if ($null -eq $key) { $key = $hive.CreateSubKey($entry.Key, $true) }
        try {
            if ($entry.Present) { $key.SetValue($entry.Name, $entry.Value, [Microsoft.Win32.RegistryValueKind]$entry.Kind) }
            else { $key.DeleteValue($entry.Name, $false) }
        }
        finally { $key.Dispose() }
    }
}

# Preflight every available baseline before stopping the task or changing settings.
$system = Read-State 'system-state.clixml'
if ($null -eq $system) { throw 'Missing system-state.clixml; refusing an unowned/unrecoverable uninstall.' }
$activeGuid = [guid]::Empty
if (-not [guid]::TryParse([string]$system.ActiveScheme, [ref]$activeGuid)) { throw 'Invalid saved active scheme GUID.' }
foreach ($name in @('balanced-before.pow', 'active-before.pow')) {
    $path = Join-Path $BackupDir $name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-Item -LiteralPath $path).Length -eq 0) { throw "Missing/empty power backup: $path" }
}
$network = Read-State 'network-state.clixml'
$diag = Read-State 'diagtrack-state.clixml'
$user = Read-State 'user-state.clixml'
$starship = Read-State 'starship-state.clixml'
$userExtra = Read-State 'user-extra-state.clixml'
$wsl = Read-State 'wsl-state.clixml'
$extraServices = @(
    foreach ($name in @('MapsBroker', 'SysMain', 'ZoomCptService')) {
        $state = Read-State "extra-service-$name-state.clixml"
        if ($null -eq $state) { continue }
        if ($state.Name -ne $name) { throw "Invalid saved service name for '$name'." }
        if (-not $state.Exists) { continue }
        $start = @($state.Registry | Where-Object Name -eq 'Start')
        if ($start.Count -ne 1 -or -not $start[0].Present -or [int]$start[0].Value -notin @(2, 3, 4)) { throw "Invalid original startup value for '$name'." }
        Get-Service -Name $name | Out-Null
        $state
    }
)
$userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
foreach ($state in @($user, $starship, $userExtra, $wsl)) {
    if ($null -ne $state -and $state.UserSid -ne $userSid) { throw 'Optional user backup belongs to another user. Run rollback as the original invoking user.' }
}
if ($null -ne $starship -and $starship.Existed -and -not (Test-Path -LiteralPath (Join-Path $BackupDir 'starship-before.toml') -PathType Leaf)) { throw 'Missing original Starship file.' }
if ($null -ne $wsl) {
    if ($wsl.Path -ne [IO.Path]::GetFullPath((Join-Path $HOME '.wslconfig'))) { throw 'WSL baseline belongs to a different home path.' }
    if ($wsl.Existed -and -not (Test-Path -LiteralPath (Join-Path $BackupDir '.wslconfig.bak') -PathType Leaf)) { throw 'Missing original .wslconfig backup.' }
}
if ($null -ne $diag -and $diag.Exists) {
    $startEntry = @($diag.Registry | Where-Object Name -eq 'Start')
    if ($startEntry.Count -ne 1 -or -not $startEntry[0].Present -or [int]$startEntry[0].Value -notin @(2, 3, 4)) { throw 'Invalid original DiagTrack startup value.' }
    Get-Service -Name DiagTrack | Out-Null
}
$nicRestore = [Collections.Generic.List[object]]::new()
if ($null -ne $network) {
    if ($network.InstallDir -ne $InstallDir) { throw 'InstallDir does not match the network baseline.' }
    foreach ($name in @('pacingprofile', 'timestamps', 'rsc')) {
        if (-not $network.Tcp.ContainsKey($name) -or $network.Tcp[$name] -notmatch '^[a-zA-Z0-9]+$') { throw "Invalid saved TCP $name." }
    }
    $snapshotPath = Join-Path $BackupDir 'adapter-props-before.json'
    if (-not (Test-Path -LiteralPath $snapshotPath -PathType Leaf)) { throw 'Missing adapter-props-before.json.' }
    $snapshots = @(Get-Content -LiteralPath $snapshotPath -Raw | ConvertFrom-Json)
    $allowed = @('*IPChecksumOffloadIPv4', '*TCPChecksumOffloadIPv4', '*TCPChecksumOffloadIPv6', '*UDPChecksumOffloadIPv4', '*UDPChecksumOffloadIPv6', '*LsoV2IPv4', '*LsoV2IPv6', '*RSS', '*IdleRestriction', 'StaPreferredBand', '*EEE', 'EEELinkAdvertisement', 'AdvancedEEE', 'EnableGreenEthernet', 'PowerSavingMode', 'GigaLite')
    $adapters = @(Get-NetAdapter -IncludeHidden | Where-Object {
        $_.HardwareInterface -and -not $_.Virtual -and [string]$_.Status -ne 'NotPresent' -and
        "$($_.Name) $($_.InterfaceDescription)" -notmatch '(?i)Hyper-V|vEthernet|WSL|Tailscale|Bluetooth|Loopback|Virtual|VPN'
    })
    foreach ($saved in $snapshots) {
        if ($allowed -notcontains $saved.RegistryKeyword) { throw "Backup contains a non-tuning NIC keyword: $($saved.RegistryKeyword)." }
        $found = @($adapters | Where-Object { [string]$_.InterfaceGuid -eq $saved.InterfaceGuid })
        if ($found.Count -ne 1) { throw "Reconnect saved physical adapter '$($saved.AdapterName)' before rollback; no changes made." }
        $adapter = $found[0]
        $properties = @(Get-NetAdapterAdvancedProperty -Name ([WildcardPattern]::Escape($adapter.Name)) -AllProperties -IncludeHidden)
        $foundProperty = @($properties | Where-Object RegistryKeyword -eq $saved.RegistryKeyword)
        if ($foundProperty.Count -ne 1) { throw "Original NIC keyword unavailable: $($saved.RegistryKeyword) on '$($adapter.Name)'." }
        $property = $foundProperty[0]
        if (@($saved.RegistryValue).Count -eq 0) { throw 'Empty original NIC value; refusing to guess.' }
        foreach ($value in @($saved.RegistryValue)) {
            if (@($property.ValidRegistryValues) -notcontains [string]$value) { throw "Original NIC value no longer supported: $($saved.RegistryKeyword)=$value." }
        }
        if ((@($property.RegistryValue) -join ',') -ne (@($saved.RegistryValue) -join ',')) {
            $nicRestore.Add([pscustomobject]@{ Adapter=$adapter; Property=$property; Values=[string[]]@($saved.RegistryValue) })
        }
    }
}

# Stop and wait before restoring TCP so a concurrent SYSTEM instance cannot undo rollback.
if ($null -ne $network) {
    $task = @(Get-ScheduledTask -TaskPath '\' | Where-Object TaskName -eq 'WinLaptopTuning-SyncAcDcNet')
    if ($task.Count -gt 0) {
        Disable-ScheduledTask -InputObject $task[0] | Out-Null
        Stop-ScheduledTask -InputObject $task[0]
        $deadline = [DateTime]::UtcNow.AddSeconds(65)
        while ((Get-ScheduledTask -TaskPath '\' -TaskName 'WinLaptopTuning-SyncAcDcNet').State -eq 'Running') {
            if ([DateTime]::UtcNow -ge $deadline) { throw 'AC/DC sync task did not stop; rollback halted.' }
            Start-Sleep -Milliseconds 100
        }
        Unregister-ScheduledTask -TaskPath '\' -TaskName 'WinLaptopTuning-SyncAcDcNet' -Confirm:$false
    }
    $helper = Join-Path $InstallDir 'sync-acdc-net.ps1'
    if (Test-Path -LiteralPath $helper -PathType Leaf) { Remove-Item -LiteralPath $helper }
}
Restore-RegistryValues @($system.Registry)
if ($null -ne $network) {
    Restore-RegistryValues @($network.Registry)
    $modified = @{}
    foreach ($change in $nicRestore) {
        Set-NetAdapterAdvancedProperty -InputObject $change.Property -RegistryValue $change.Values -NoRestart
        $modified[[string]$change.Adapter.InterfaceGuid] = $change.Adapter
    }
    foreach ($adapter in $modified.Values) { Restart-NetAdapter -InputObject $adapter -Confirm:$false }
    Invoke-NativeChecked $netsh @('int', 'tcp', 'set', 'global', "pacingprofile=$($network.Tcp['pacingprofile'])", "timestamps=$($network.Tcp['timestamps'])", "rsc=$($network.Tcp['rsc'])") | Out-Null
    Set-SmbClientConfiguration -EnableBandwidthThrottling ([bool]$network.SmbBandwidthThrottling) -Force
}

# Import cannot replace an existing GUID; retain a recovery plan on partial failure.
$tempScheme = [guid]::NewGuid().ToString()
Invoke-NativeChecked $powercfg @('/import', (Join-Path $BackupDir 'balanced-before.pow'), $tempScheme) | Out-Null
try {
    Invoke-NativeChecked $powercfg @('/setactive', $tempScheme) | Out-Null
    $plans = (Invoke-NativeChecked $powercfg @('/list')) -join "`n"
    if ($plans -match [regex]::Escape($balanced)) { Invoke-NativeChecked $powercfg @('/delete', $balanced) | Out-Null }
    Invoke-NativeChecked $powercfg @('/import', (Join-Path $BackupDir 'balanced-before.pow'), $balanced) | Out-Null
    if ($system.ActiveScheme -ne $balanced -and $plans -notmatch [regex]::Escape([string]$system.ActiveScheme)) {
        Invoke-NativeChecked $powercfg @('/import', (Join-Path $BackupDir 'active-before.pow'), [string]$system.ActiveScheme) | Out-Null
    }
    Invoke-NativeChecked $powercfg @('/setactive', [string]$system.ActiveScheme) | Out-Null
    Invoke-NativeChecked $powercfg @('/delete', $tempScheme) | Out-Null
}
catch { throw "Power rollback incomplete; recovery plan $tempScheme retained if present. $($_.Exception.Message)" }
if ($null -ne $diag -and $diag.Exists) {
    $startup = switch ([int]$startEntry[0].Value) { 2 { 'Automatic' }; 3 { 'Manual' }; 4 { 'Disabled' } }
    if ($diag.WasRunning -and $startup -eq 'Disabled') {
        Set-Service -Name DiagTrack -StartupType Manual
        Start-Service -Name DiagTrack
    }
    Set-Service -Name DiagTrack -StartupType $startup
    Restore-RegistryValues @($diag.Registry)
    if ($diag.WasRunning) {
        if ((Get-Service -Name DiagTrack).Status -ne 'Running') { Start-Service -Name DiagTrack }
    }
    else { Stop-Service -Name DiagTrack }
}
foreach ($state in $extraServices) {
    $startup = switch ([int](@($state.Registry | Where-Object Name -eq 'Start')[0].Value)) { 2 { 'Automatic' }; 3 { 'Manual' }; 4 { 'Disabled' } }
    if ($state.WasRunning -and $startup -eq 'Disabled') {
        Set-Service -Name $state.Name -StartupType Manual
        Start-Service -Name $state.Name
    }
    Set-Service -Name $state.Name -StartupType $startup
    Restore-RegistryValues @($state.Registry)
    if ($state.WasRunning) {
        if ((Get-Service -Name $state.Name).Status -ne 'Running') { Start-Service -Name $state.Name }
    }
    else { Stop-Service -Name $state.Name }
}
if ($null -ne $user) { Restore-RegistryValues @($user.Registry) }
if ($null -ne $userExtra) { Restore-RegistryValues @($userExtra.Registry) }
if ($null -ne $wsl) {
    if ($wsl.Existed) { Copy-Item -LiteralPath (Join-Path $BackupDir '.wslconfig.bak') -Destination $wsl.Path -Force }
    elseif (Test-Path -LiteralPath $wsl.Path -PathType Leaf) { Remove-Item -LiteralPath $wsl.Path }
}
if ($null -ne $starship) {
    if ($starship.Existed) {
        New-Item -ItemType Directory -Path (Split-Path -Parent $starship.Path) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $BackupDir 'starship-before.toml') -Destination $starship.Path -Force
    }
    elseif (Test-Path -LiteralPath $starship.Path -PathType Leaf) { Remove-Item -LiteralPath $starship.Path }
}
Write-Output "Original saved state restored. Baselines retained in '$BackupDir'. Reboot for all settings to take effect."
