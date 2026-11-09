#requires -Version 7.0
<#
.SYNOPSIS
Mirror ~/.harness using its .gitignore rules. Never includes ~/.pi.
.EXAMPLE
./backup-harness.ps1
.EXAMPLE
./backup-harness.ps1 -Push
.NOTES
Default: sync only. -Push explicitly authorizes scoped commit and push.
Old mirror trees are retained in ../.harness-backups/<unique-id>/previous.
Backups inherit local filesystem permissions: keep them private, never publish. Review before
manually deleting. A failed push leaves the local commit; retry git push.
#>
[CmdletBinding()]
param(
    [string]$Source = (Join-Path $HOME '.harness'),
    [string]$Repository = $PSScriptRoot,
    [string]$BackupRoot,
    [switch]$Push,
    [string]$Message = 'Mirror canonical harness configuration'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-Git([string[]]$GitArgs, [int[]]$Allowed = @(0)) {
    $info = [Diagnostics.ProcessStartInfo]::new('git')
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    foreach ($arg in $GitArgs) { $info.ArgumentList.Add($arg) }
    foreach ($name in @('GIT_DIR','GIT_WORK_TREE','GIT_INDEX_FILE','GIT_COMMON_DIR','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES')) {
        $null = $info.Environment.Remove($name)
    }
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $info
    try {
        $null = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(120000)) {
            $process.Kill($true)
            $process.WaitForExit()
            throw 'Git operation timed out (diagnostics withheld).'
        }
        $text = $stdout.GetAwaiter().GetResult()
        $null = $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode -notin $Allowed) { throw "Git operation failed (exit $($process.ExitCode); diagnostics withheld)." }
        return $text
    } finally { $process.Dispose() }
}
function Get-FullPath([string]$Path) {
    return [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path))
}
function Test-Within([string]$Child, [string]$Parent) {
    $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $prefix = $Parent.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    return $Child.Equals($Parent, $comparison) -or $Child.StartsWith($prefix, $comparison)
}
function Assert-NoLink([string]$Path) {
    $cursor = $Path
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            if (((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw 'Linked root/ancestor is not permitted.'
            }
        }
        $parent = [IO.Path]::GetDirectoryName($cursor)
        if ($parent -eq $cursor) { break }
        $cursor = $parent
    }
}
function Test-LinkedPath([string]$Path, [string]$Root) {
    $cursor = $Path
    while ($cursor -ne $Root) {
        if (((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return $true }
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
    return $false
}

$stage = $null
$metadata = $null
$backup = $null
$previousMoved = $false
$committed = $false
$lock = $null
try {
    $repo = Get-FullPath $Repository
    $sourceRoot = Get-FullPath $Source
    Assert-NoLink $repo
    Assert-NoLink $sourceRoot
    if (-not (Test-Path -LiteralPath $sourceRoot -PathType Container)) { throw 'Source directory is missing.' }
    if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot '.gitignore') -PathType Leaf)) { throw 'Source .gitignore is required.' }
    $actualRepo = Get-FullPath ((Invoke-Git @('-C', $repo, 'rev-parse', '--show-toplevel')).Trim())
    if ($actualRepo -ne $repo) { throw 'Repository must be its Git top-level directory.' }
    if ((Test-Within $sourceRoot $repo) -or (Test-Within $repo $sourceRoot)) { throw 'Source and repository must not overlap.' }
    $destination = Join-Path $repo '.HARNESS'
    Assert-NoLink $destination
    if ((Test-Path -LiteralPath $destination) -and -not (Test-Path -LiteralPath $destination -PathType Container)) { throw 'Mirror is not a directory.' }
    if (-not $BackupRoot) { $BackupRoot = Join-Path ([IO.Path]::GetDirectoryName($repo)) '.harness-backups' }
    $backupBase = Get-FullPath $BackupRoot
    Assert-NoLink $backupBase
    if ((Test-Within $backupBase $repo) -or (Test-Within $repo $backupBase) -or
        (Test-Within $backupBase $sourceRoot) -or (Test-Within $sourceRoot $backupBase)) { throw 'Backup root must be disjoint from source and repository.' }
    if ([IO.Path]::GetPathRoot($backupBase) -ne [IO.Path]::GetPathRoot($repo)) { throw 'Backup must be on the repository drive for safe rename.' }
    if ($Push) {
        $null = Invoke-Git @('-C', $repo, 'diff', '--cached', '--quiet')
        $branch = (Invoke-Git @('-C', $repo, 'branch', '--show-current')).Trim()
        if (-not $branch) { throw 'Push requires an attached branch.' }
        $null = Invoke-Git @('-C', $repo, 'rev-parse', '--verify', '@{upstream}')
    }
    $lockPath = Join-Path $repo '.harness-backup.lock'
    # New-Item without -Force is an exclusive lock shared by both entrypoints.
    $null = New-Item -ItemType Directory -Path $lockPath
    $lock = $lockPath
    $id = [Guid]::NewGuid().ToString('N')
    $backup = Join-Path $backupBase $id
    $null = [IO.Directory]::CreateDirectory($backup)
    # Keep the complete staging tree out of repository watchers/indexers.
    $stage = Join-Path $backup 'staging'
    $metadata = Join-Path ([IO.Path]::GetTempPath()) "harness-ignore-$id"
    $null = New-Item -ItemType Directory -Path $stage
    $null = Invoke-Git @('init', '--quiet', '--bare', '--template=', $metadata)
    # An empty private Git directory supplies only source .gitignore rules, never
    # tracked-file exemptions, repository excludes, or global user exclusions.
    $empty = if ($IsWindows) { 'NUL' } else { '/dev/null' }
    $filesText = Invoke-Git @('-c', "core.excludesFile=$empty", "--git-dir=$metadata", "--work-tree=$sourceRoot", 'ls-files', '--others', '--exclude-standard', '-z')
    $count = 0
    foreach ($relative in $filesText.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)) {
        $parts = $relative -split '/'
        if ($parts -contains '.git' -or $parts -contains '.pi') { continue }
        $inputFile = Get-FullPath (Join-Path $sourceRoot $relative)
        if (-not (Test-Within $inputFile $sourceRoot)) { throw 'Source path escaped its root.' }
        if (Test-LinkedPath $inputFile $sourceRoot) { continue }
        if (-not (Test-Path -LiteralPath $inputFile -PathType Leaf)) { throw 'Source changed during enumeration.' }
        $outputFile = Get-FullPath (Join-Path $stage $relative)
        if (-not (Test-Within $outputFile $stage)) { throw 'Output path escaped staging.' }
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($outputFile))
        [IO.File]::Copy($inputFile, $outputFile)
        $count++
    }
    if ($count -eq 0 -or -not (Test-Path -LiteralPath (Join-Path $stage '.gitignore'))) { throw 'Filtered tree is empty or excludes its own ignore policy.' }
    if (Test-Path -LiteralPath $destination) {
        [IO.Directory]::Move($destination, (Join-Path $backup 'previous'))
        $previousMoved = $true
    }
    try {
        [IO.Directory]::Move($stage, $destination)
        $stage = $null
    } catch {
        if ($previousMoved) { [IO.Directory]::Move((Join-Path $backup 'previous'), $destination); $previousMoved = $false }
        throw 'Installing mirror failed; previous mirror restored.'
    }
    Write-Output "Mirrored $count files. Recovery directory: $backup"
    if ($Push) {
        # Recheck immediately before staging: never include someone else's index.
        $null = Invoke-Git @('-C', $repo, 'diff', '--cached', '--quiet')
        $scope = @('.HARNESS','backup-harness.ps1','backup-harness.sh','tests/test-backup-harness.ps1','tests/test-backup-harness.sh')
        $existing = @($scope | Where-Object { Test-Path -LiteralPath (Join-Path $repo $_) })
        $null = Invoke-Git (@('-C', $repo, 'add', '-A', '--') + $existing)
        $changed = (Invoke-Git @('-C', $repo, 'diff', '--cached', '--name-only', '-z')).Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)
        foreach ($path in $changed) {
            if (-not $path.StartsWith('.HARNESS/', [StringComparison]::Ordinal) -and $path -notin $scope[1..4]) { throw 'Unexpected staged path; index retained for inspection.' }
        }
        if ($changed.Count -gt 0) {
            $null = Invoke-Git @('-C', $repo, 'commit', '-m', $Message)
            $committed = $true
        }
        # Also retry an earlier successful commit whose push failed.
        $null = Invoke-Git @('-C', $repo, 'push')
        Write-Output 'Scoped backup committed (if changed) and pushed.'
    }
} catch {
    if ($committed) { [Console]::Error.WriteLine('Local commit retained. Push failed; retry git push after resolving the remote failure.') }
    [Console]::Error.WriteLine("Backup failed: $($_.Exception.Message)")
    exit 1
} finally {
    if ($stage -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    if ($metadata -and (Test-Path -LiteralPath $metadata)) { Remove-Item -LiteralPath $metadata -Recurse -Force }
    if ($lock) { Remove-Item -LiteralPath $lock }
}
