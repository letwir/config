#requires -Version 7.0
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [ValidateSet('All','Client','Server')][string]$Mode = 'All',
    [ValidateRange(1,65535)][int]$Port = 90,
    [ValidateSet('Private','Domain','Public','Any')][string]$FirewallProfile = 'Private',
    [string]$MsiVersion = '10.4.0.0p1-Preview',
    [uri]$MsiUrl = 'https://github.com/PowerShell/Win32-OpenSSH/releases/download/10.4.0.0p1-Preview/OpenSSH-Win64-v10.4.0.0.msi',
    [ValidatePattern('^[A-Fa-f0-9]{64}$')][string]$MsiSha256 = '788d8643464a01eb63640a2fd746f9ed23d106b5a901a35f88dc8cd40e446ac9',
    [string]$GitSshPath = 'C:\Program Files\Git\usr\bin\ssh.exe',
    [switch]$SkipMsiInstall, [switch]$SkipWindowsTerminal,
    [switch]$SkipPowerShellProfile, [switch]$SkipGitConfig,
    [string]$BackupDir = (Join-Path $env:USERPROFILE '.ssh\tuning-backup'),
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$ClientBlock = @'
# BEGIN SSH 2026-12 Fastest+PQC
Host *
    Ciphers chacha20-poly1305@openssh.com,aes128-gcm@openssh.com,aes256-gcm@openssh.com,aes128-ctr,aes256-ctr
    MACs umac-128-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com
    Compression no
    GSSAPIAuthentication no
    ObscureKeystrokeTiming no
    IPQoS ef cs1
    IdentitiesOnly yes
    ControlMaster no
    TCPKeepAlive yes
    ServerAliveInterval 15
    ServerAliveCountMax 3
    ConnectionAttempts 2
    RekeyLimit 4G 1h
    VisualHostKey no
# END SSH 2026-12 Fastest+PQC
'@
$ServerBlock = @'
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com,curve25519-sha256,curve25519-sha256@libssh.org
Ciphers chacha20-poly1305@openssh.com,aes128-gcm@openssh.com,aes256-gcm@openssh.com
MACs umac-128-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com
Compression no
UseDNS no
KbdInteractiveAuthentication no
ClientAliveInterval 30
ClientAliveCountMax 3
MaxSessions 32
MaxStartups 16:30:64
IPQoS ef cs1
'@

# Dry-run is deliberately side-effect-free and usable on non-Windows/non-elevated hosts.
if ($DryRun) {
    Write-Output "DryRun: Mode=$Mode Port=$Port; no files, OS settings, or services changed."
    return
}
if ($MsiUrl.Scheme -ne 'https') { throw '-MsiUrl must use the https scheme.' }
if (-not $IsWindows) { throw 'Install execution requires Windows; -DryRun is portable.' }
if ($Mode -in @('All','Server')) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Server mode requires Administrator.' }
}
if (-not $PSCmdlet.ShouldProcess("SSH tuning ($Mode)", 'Back up and apply configuration')) { return }

function Save-InitialBackup([string]$Source, [string]$Name) {
    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) { return }
    $destination = Join-Path $BackupDir $Name
    if (-not (Test-Path -LiteralPath $destination)) {
        New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
        Copy-Item -LiteralPath $Source -Destination $destination
    }
}
function Write-Utf8([string]$Path, [string]$Text) {
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Set-FencedBlock([string]$Text, [string]$Block, [string]$Begin, [string]$End) {
    $pattern = '(?s)(?:\r?\n)?' + [regex]::Escape($Begin) + '.*?' + [regex]::Escape($End) + '(?:\r?\n)?'
    $clean = [regex]::Replace($Text, $pattern, "`n")
    $clean = $clean.TrimEnd("`r", "`n")
    if ($clean.Length) { return $clean + "`n`n" + $Block.Trim() + "`n" }
    return $Block.Trim() + "`n"
}
function Test-MicrosoftSignature([string]$Path) {
    $signature = Get-AuthenticodeSignature -LiteralPath $Path
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '(^|,\s*)CN=Microsoft Corporation(,|$)') {
        throw 'Downloaded MSI must have a valid Microsoft Corporation Authenticode signature.'
    }
}

if ($Mode -in @('All','Client')) {
    $sshDir = Join-Path $env:USERPROFILE '.ssh'
    $clientConfig = Join-Path $sshDir 'config'
    Save-InitialBackup $clientConfig 'config.initial'
    $current = if (Test-Path -LiteralPath $clientConfig) { [IO.File]::ReadAllText($clientConfig) } else { '' }
    $updated = Set-FencedBlock $current $ClientBlock '# BEGIN SSH 2026-12 Fastest+PQC' '# END SSH 2026-12 Fastest+PQC'
    Write-Utf8 $clientConfig $updated

    if (-not $SkipWindowsTerminal) {
        $local = [Environment]::GetFolderPath('LocalApplicationData')
        foreach ($settings in @((Join-Path $local 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'), (Join-Path $local 'Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json'))) {
            if (-not (Test-Path -LiteralPath $settings -PathType Leaf)) { continue }
            Save-InitialBackup $settings (([IO.Path]::GetFileName((Split-Path -Parent (Split-Path -Parent $settings)))) + '.settings.initial.json')
            $jsonText = [IO.File]::ReadAllText($settings)
            $json = ConvertFrom-Json -InputObject $jsonText -AsHashtable
            $changed = $false
            foreach ($profile in $json.profiles.list) {
                if ($profile.commandline -is [string] -and $profile.commandline -match '^\s*ssh(?:\.exe)?\s+') {
                    $args = $profile.commandline.Trim() -replace '^ssh(?:\.exe)?\s*', ''
                    $profile.commandline = '"' + $GitSshPath + '"' + $(if ($args) { ' ' + $args })
                    $changed = $true
                }
            }
            if ($changed) {
                $serialized = ConvertTo-Json -InputObject $json -Depth 100
                $null = ConvertFrom-Json -InputObject $serialized
                Write-Utf8 $settings $serialized
            }
        }
    }
    if (-not $SkipPowerShellProfile) {
        $aliasBlock = @'
# BEGIN SSH 2026-12 Git Bash OpenSSH aliases
$script:SshGitBin = 'GIT_SSH_BIN'
function ssh { & (Join-Path $script:SshGitBin 'ssh.exe') @args }
function scp { & (Join-Path $script:SshGitBin 'scp.exe') @args }
function sftp { & (Join-Path $script:SshGitBin 'sftp.exe') @args }
function ssh-keygen { & (Join-Path $script:SshGitBin 'ssh-keygen.exe') @args }
function ssh-keyscan { & (Join-Path $script:SshGitBin 'ssh-keyscan.exe') @args }
# END SSH 2026-12 Git Bash OpenSSH aliases
'@ -replace 'GIT_SSH_BIN', ([IO.Path]::GetDirectoryName($GitSshPath).Replace("'", "''"))
        foreach ($edition in @('PowerShell','WindowsPowerShell')) {
            $documents = [Environment]::GetFolderPath('MyDocuments')
            $profilePath = Join-Path $documents "$edition\Microsoft.PowerShell_profile.ps1"
            Save-InitialBackup $profilePath "$edition.profile.initial.ps1"
            $existing = if (Test-Path -LiteralPath $profilePath) { [IO.File]::ReadAllText($profilePath) } else { '' }
            $merged = Set-FencedBlock $existing $aliasBlock '# BEGIN SSH 2026-12 Git Bash OpenSSH aliases' '# END SSH 2026-12 Git Bash OpenSSH aliases'
            Write-Utf8 $profilePath $merged
        }
    }
    if (-not $SkipGitConfig) {
        $forward = $GitSshPath.Replace('\','/')
        $prior = & git config --global --get core.sshCommand 2>$null
        if ($LASTEXITCODE -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $BackupDir 'git-core-sshCommand.initial'))) {
            New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $BackupDir 'git-core-sshCommand.initial'), [string]$prior)
        }
        & git config --global core.sshCommand ('"' + $forward + '"')
        if ($LASTEXITCODE -ne 0) { throw 'git config failed while setting core.sshCommand.' }
    }
}

if ($Mode -in @('All','Server')) {
    if (-not $SkipMsiInstall) {
        $tempMsi = Join-Path ([IO.Path]::GetTempPath()) ("openssh-" + [guid]::NewGuid().ToString('N') + '.msi')
        try {
            Invoke-WebRequest -Uri $MsiUrl -OutFile $tempMsi
            $actual = (Get-FileHash -LiteralPath $tempMsi -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($actual -ne $MsiSha256.ToLowerInvariant()) { throw "MSI SHA256 mismatch for version $MsiVersion." }
            Test-MicrosoftSignature $tempMsi
            $arguments = @('/i', ('"' + $tempMsi + '"'), '/qn', '/norestart')
            $process = Start-Process -FilePath 'msiexec.exe' -ArgumentList $arguments -Wait -PassThru
            if ($process.ExitCode -notin @(0,3010)) { throw "msiexec failed with exit code $($process.ExitCode)." }
        } finally { Remove-Item -LiteralPath $tempMsi -Force -ErrorAction SilentlyContinue }
    }
    $sshRoot = 'C:\Program Files\OpenSSH'
    $sshd = Join-Path $sshRoot 'sshd.exe'
    $configPath = Join-Path $env:ProgramData 'ssh\sshd_config'
    if (-not (Test-Path -LiteralPath $sshd -PathType Leaf)) { throw "Expected OpenSSH server executable not found under $sshRoot." }
    $hadInitialConfig = Test-Path -LiteralPath $configPath
    if (-not $hadInitialConfig) {
        New-Item -ItemType Directory -Path (Split-Path -Parent $configPath) -Force | Out-Null
        $defaultConfig = Join-Path $sshRoot 'sshd_config_default'
        if (Test-Path -LiteralPath $defaultConfig -PathType Leaf) {
            Copy-Item -LiteralPath $defaultConfig -Destination $configPath
        }
        $hostKeys = @(Get-ChildItem -LiteralPath (Split-Path -Parent $configPath) -Filter 'ssh_host_*_key' -File -ErrorAction SilentlyContinue)
        if ($hostKeys.Count -eq 0) {
            & (Join-Path $sshRoot 'ssh-keygen.exe') -t ed25519 -f (Join-Path $env:ProgramData 'ssh\ssh_host_ed25519_key') -N ''
            if ($LASTEXITCODE -ne 0) { throw "ssh-keygen failed with exit code $LASTEXITCODE while creating a host key." }
        }
    }
    Save-InitialBackup $configPath 'sshd_config.initial'
    $before = if (Test-Path -LiteralPath $configPath) { [IO.File]::ReadAllText($configPath) } else { '' }
    $serverBegin = '# BEGIN SSH 2026-12 Server tuning'
    $serverEnd = '# END SSH 2026-12 Server tuning'
    $after = [regex]::Replace($before, '(?s)(?:\r?\n)?' + [regex]::Escape($serverBegin) + '.*?' + [regex]::Escape($serverEnd) + '(?:\r?\n)?', "`n")
    $match = [regex]::Match($after, '(?m)^\s*Match\b')
    $globalText = if ($match.Success) { $after.Substring(0, $match.Index) } else { $after }
    if ($globalText -match '(?m)^\s*Port\s+\d+\s*\r?$') {
        $globalText = [regex]::Replace($globalText, '(?m)^\s*Port\s+\d+\s*$', "Port $Port")
    } else { $globalText = "Port $Port`n" + $globalText }
    $block = "$serverBegin`n$ServerBlock`n$serverEnd`n"
    if ($match.Success) {
        $tail = $after.Substring($match.Index)
        $after = $globalText.TrimEnd("`r", "`n") + "`n" + $block + $tail
    } else { $after = $globalText.TrimEnd("`r", "`n") + "`n" + $block }
    Write-Utf8 $configPath $after
    try {
        $validationOutput = @(& $sshd -t -f $configPath 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "sshd -t rejected the updated configuration (exit $LASTEXITCODE): $($validationOutput -join [Environment]::NewLine)" }
        Set-Service -Name sshd -StartupType Automatic
        Restart-Service -Name sshd -ErrorAction Stop
    } catch {
        $initial = Join-Path $BackupDir 'sshd_config.initial'
        if ($hadInitialConfig -and (Test-Path -LiteralPath $initial)) { Copy-Item -LiteralPath $initial -Destination $configPath -Force }
        elseif (-not $hadInitialConfig -and (Test-Path -LiteralPath $configPath)) { Remove-Item -LiteralPath $configPath -Force }
        throw
    }
    $ruleName = "OpenSSH-Server-In-TCP-$Port"
    $rule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
    if ($rule) {
        Set-NetFirewallRule -Name $ruleName -Enabled True -Profile $FirewallProfile -Direction Inbound -Action Allow
        Get-NetFirewallPortFilter -AssociatedNetFirewallRule $rule | Set-NetFirewallPortFilter -Protocol TCP -LocalPort $Port
    }
    else { New-NetFirewallRule -Name $ruleName -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Port -Profile $FirewallProfile | Out-Null }
}
Write-Output "SSH tuning installed for Mode=$Mode Port=$Port."
