#requires -Version 7.0
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [ValidateSet('All','Client','Server')][string]$Mode = 'All',
    [ValidateRange(1,65535)][int]$Port = 90,
    [string]$BackupDir = (Join-Path $env:USERPROFILE '.ssh\tuning-backup'),
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
if ($DryRun) {
    Write-Output "DryRun: Mode=$Mode Port=$Port; no files, OS settings, or services changed."
    return
}
if (-not $IsWindows) { throw 'Uninstall execution requires Windows; -DryRun is portable.' }
if ($Mode -in @('All','Server')) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Server mode requires Administrator.' }
}
if (-not $PSCmdlet.ShouldProcess("SSH tuning ($Mode)", 'Restore saved configuration and remove firewall rule')) { return }
function Restore-File([string]$Backup, [string]$Destination) {
    if (Test-Path -LiteralPath $Backup -PathType Leaf) {
        $parent = Split-Path -Parent $Destination
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item -LiteralPath $Backup -Destination $Destination -Force
    }
}
function Remove-Fenced([string]$Path, [string]$Begin, [string]$End) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $text = [IO.File]::ReadAllText($Path)
    $pattern = '(?s)(?:\r?\n)?' + [regex]::Escape($Begin) + '.*?' + [regex]::Escape($End) + '(?:\r?\n)?'
    $updated = [regex]::Replace($text, $pattern, "`n").Trim("`r", "`n")
    [IO.File]::WriteAllText($Path, $(if ($updated) { $updated + "`n" } else { '' }), [Text.UTF8Encoding]::new($false))
}
if ($Mode -in @('All','Client')) {
    $client = Join-Path $env:USERPROFILE '.ssh\config'
    $clientBackup = Join-Path $BackupDir 'config.initial'
    if (Test-Path -LiteralPath $clientBackup) { Restore-File $clientBackup $client }
    else { Remove-Fenced $client '# BEGIN SSH 2026-12 Fastest+PQC' '# END SSH 2026-12 Fastest+PQC' }
    foreach ($edition in @('PowerShell','WindowsPowerShell')) {
        $profile = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "$edition\Microsoft.PowerShell_profile.ps1"
        $saved = Join-Path $BackupDir "$edition.profile.initial.ps1"
        if (Test-Path -LiteralPath $saved) { Restore-File $saved $profile }
        else { Remove-Fenced $profile '# BEGIN SSH 2026-12 Git Bash OpenSSH aliases' '# END SSH 2026-12 Git Bash OpenSSH aliases' }
    }
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    foreach ($settings in @((Join-Path $local 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'), (Join-Path $local 'Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json'))) {
        $package = [IO.Path]::GetFileName((Split-Path -Parent (Split-Path -Parent $settings)))
        $saved = Join-Path $BackupDir ($package + '.settings.initial.json')
        if (Test-Path -LiteralPath $saved) { Restore-File $saved $settings }
    }
    $gitBackup = Join-Path $BackupDir 'git-core-sshCommand.initial'
    if (Test-Path -LiteralPath $gitBackup) {
        $prior = [IO.File]::ReadAllText($gitBackup)
        & git config --global core.sshCommand $prior
        if ($LASTEXITCODE -ne 0) { throw 'Could not restore saved git core.sshCommand.' }
    } else { & git config --global --unset core.sshCommand 2>$null }
}
if ($Mode -in @('All','Server')) {
    $config = Join-Path $env:ProgramData 'ssh\sshd_config'
    $backup = Join-Path $BackupDir 'sshd_config.initial'
    if (Test-Path -LiteralPath $backup) {
        Restore-File $backup $config
    } else {
        Remove-Fenced $config '# BEGIN SSH 2026-12 Server tuning' '# END SSH 2026-12 Server tuning'
        $text = if (Test-Path -LiteralPath $config) { [IO.File]::ReadAllText($config) } else { '' }
        $text = [regex]::Replace($text, '(?m)^\s*Port\s+' + $Port + '\s*\r?\n?', '')
        [IO.File]::WriteAllText($config, $text, [Text.UTF8Encoding]::new($false))
    }
    $sshd = 'C:\Program Files\OpenSSH\sshd.exe'
    if (Test-Path -LiteralPath $sshd -PathType Leaf) {
        $test = Start-Process -FilePath $sshd -ArgumentList @('-t','-f',$config) -Wait -PassThru -NoNewWindow
        if ($test.ExitCode -ne 0) { throw "Restored sshd configuration failed validation (exit $($test.ExitCode)); service was not restarted." }
        Restart-Service -Name sshd -ErrorAction Stop
    }
    Remove-NetFirewallRule -Name "OpenSSH-Server-In-TCP-$Port" -ErrorAction SilentlyContinue
}
Write-Output "SSH tuning uninstall/restore completed for Mode=$Mode Port=$Port."
