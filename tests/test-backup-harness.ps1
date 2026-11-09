#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path $PSScriptRoot) 'backup-harness.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('harness-test-' + [Guid]::NewGuid().ToString('N'))
$savedGlobal = $env:GIT_CONFIG_GLOBAL
function Assert($Condition, $Message) { if (-not $Condition) { throw $Message } }
function Put($Path, $Text) {
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Git([string[]]$Arguments) {
    $out = & git.exe @Arguments 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'Fixture git failed.' }
    return $out
}
try {
    $source = Join-Path $root 'source with spaces'
    $repo = Join-Path $root 'repo with spaces'
    $backup = Join-Path $root 'backups'
    $null = [IO.Directory]::CreateDirectory($source)
    $null = [IO.Directory]::CreateDirectory($repo)
    $null = Git @('init', '--quiet', $repo)
    $null = Git @('-C', $repo, 'config', 'user.email', 'fixture@example.invalid')
    $null = Git @('-C', $repo, 'config', 'user.name', 'Fixture')
    Put (Join-Path $repo 'unrelated.txt') 'keep'
    $null = Git @('-C', $repo, 'add', 'unrelated.txt')
    $null = Git @('-C', $repo, 'commit', '--quiet', '-m', 'fixture')
    Put (Join-Path $source '.gitignore') ".env*`n*.tmp`nignored/*`n!ignored/keep.txt`n"
    Put (Join-Path $source '.env') 'synthetic-not-a-real-secret'
    Put (Join-Path $source 'drop.tmp') 'excluded'
    Put (Join-Path $source 'ignored/keep.txt') 'included'
    Put (Join-Path $source 'ignored/drop.txt') 'excluded'
    Put (Join-Path $source 'nested/.gitignore') "*.log`n"
    Put (Join-Path $source 'nested/drop.log') 'excluded'
    Put (Join-Path $source 'nested/日本語 file.txt') 'unicode'
    Put (Join-Path $source 'token-auth-doc.md') 'legitimate documentation'
    Put (Join-Path $source '.git/config') 'must not copy metadata'
    Put (Join-Path $source '.pi/sentinel') 'must not copy pi'
    Put (Join-Path $repo '.HARNESS/stale.txt') 'old mirror'
    Put (Join-Path $root 'global-ignore') 'token-auth-doc.md'
    $env:GIT_CONFIG_GLOBAL = Join-Path $root 'fixture.gitconfig'
    $null = Git @('config', '--file', $env:GIT_CONFIG_GLOBAL, 'core.excludesFile', (Join-Path $root 'global-ignore'))
    Put (Join-Path $root 'template/info/exclude') 'token-auth-doc.md'
    $null = Git @('config', '--file', $env:GIT_CONFIG_GLOBAL, 'init.templateDir', (Join-Path $root 'template'))
    & pwsh -NoProfile -File $script -Source $source -Repository $repo -BackupRoot $backup
    Assert ($LASTEXITCODE -eq 0) 'Sync failed.'
    $dest = Join-Path $repo '.HARNESS'
    foreach ($name in @('.env','drop.tmp','ignored/drop.txt','nested/drop.log','.git','.pi','stale.txt')) {
        Assert (-not (Test-Path -LiteralPath (Join-Path $dest $name))) "Unexpected path: $name"
    }
    foreach ($name in @('.gitignore','ignored/keep.txt','token-auth-doc.md','nested/日本語 file.txt')) {
        Assert (Test-Path -LiteralPath (Join-Path $dest $name)) "Missing path: $name"
    }
    Assert (@(Get-ChildItem $backup -Recurse -Filter stale.txt).Count -eq 1) 'Previous mirror not retained.'
    $null = Git @('-C', $repo, 'diff', '--cached', '--quiet')
    $before = (Get-FileHash (Join-Path $dest 'token-auth-doc.md')).Hash
    & pwsh -NoProfile -File $script -Source $source -Repository $repo -BackupRoot $backup
    Assert ($LASTEXITCODE -eq 0) 'Second sync failed.'
    Assert ((Get-FileHash (Join-Path $dest 'token-auth-doc.md')).Hash -eq $before) 'Not idempotent.'
    # A pre-existing index must fail before the mirror is changed, even without upstream.
    Put (Join-Path $repo 'unrelated.txt') 'staged user work'
    $null = Git @('-C', $repo, 'add', 'unrelated.txt')
    & pwsh -NoProfile -File $script -Source $source -Repository $repo -BackupRoot $backup -Push 2>$null
    Assert ($LASTEXITCODE -ne 0) 'Push accepted existing index.'
    Assert ((Git @('-C', $repo, 'diff', '--cached', '--name-only')) -eq 'unrelated.txt') 'User index altered.'
    & pwsh -NoProfile -File $script -Source $repo -Repository $repo -BackupRoot $backup 2>$null
    Assert ($LASTEXITCODE -ne 0) 'Overlapping roots accepted.'
    & pwsh -NoProfile -File $script -Source $source -Repository $repo -BackupRoot (Join-Path $repo 'unsafe-backup') 2>$null
    Assert ($LASTEXITCODE -ne 0) 'In-repository backup accepted.'
    $null = Git @('-C', $repo, 'reset', '--quiet')
    $remote = Join-Path $root 'remote.git'
    $null = Git @('init', '--bare', '--quiet', $remote)
    $null = Git @('-C', $repo, 'remote', 'add', 'origin', $remote)
    $null = Git @('-C', $repo, 'push', '--quiet', '-u', 'origin', 'HEAD')
    # A junction is available without symlink privileges on Windows.
    if ($IsWindows) {
        $junction = Join-Path $source 'linked'
        $null = New-Item -ItemType Junction -Path $junction -Target (Join-Path $source 'ignored')
    }
    & pwsh -NoProfile -File $script -Source $source -Repository $repo -BackupRoot $backup -Push
    Assert ($LASTEXITCODE -eq 0) 'Fixture push failed.'
    Assert (-not (Test-Path -LiteralPath (Join-Path $dest 'linked'))) 'Junction copied.'
    Assert ((Git @('-C', $repo, 'rev-parse', 'HEAD')) -eq (Git @('--git-dir', $remote, 'rev-parse', 'HEAD'))) 'Remote not updated.'
    Put (Join-Path $source 'new.txt') 'new commit retained after failed push'
    $oldHead = Git @('-C', $repo, 'rev-parse', 'HEAD')
    $null = Git @('-C', $repo, 'remote', 'set-url', 'origin', (Join-Path $root 'missing.git'))
    & pwsh -NoProfile -File $script -Source $source -Repository $repo -BackupRoot $backup -Push 2>$null
    Assert ($LASTEXITCODE -ne 0) 'Invalid remote accepted.'
    Assert ((Git @('-C', $repo, 'rev-parse', 'HEAD')) -ne $oldHead) 'Failed push lost local commit.'
    $null = Git @('-C', $repo, 'diff', '--cached', '--quiet')
    Write-Output 'PASS: PowerShell sync, ignores, Unicode, metadata/pi/links, backup/prune, rerun, guards, local push and failed-push recovery.'
} finally {
    $env:GIT_CONFIG_GLOBAL = $savedGlobal
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
