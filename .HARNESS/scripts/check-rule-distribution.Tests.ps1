$script:Doctor = Join-Path $PSScriptRoot 'check-rule-distribution.ps1'
function Set-Utf8NoBom([string]$path, [string]$value) { [IO.File]::WriteAllText($path,$value,[Text.UTF8Encoding]::new($false)) }
function New-Fixture([string]$mode='exact') {
    $root=Join-Path ([IO.Path]::GetTempPath()) ('rule-doctor-'+[guid]::NewGuid().ToString('N'))
    $harness=Join-Path $root 'harness'; $homeRoot=Join-Path $root 'home'
    $pi=Join-Path $homeRoot '.pi\agent'
    New-Item -ItemType Directory -Force -Path (Join-Path $harness 'rules'),(Join-Path $pi 'rules')|Out-Null
    $canonical="@lrf=1|aud=LLM|scope=x`nR|alpha|*|MUST|RO_LOCAL|x`nR|beta|*|MUST|RO_LOCAL|x`n"
    $client=$canonical
    if($mode -eq 'allowed'){$client=$client.Replace("R|beta|*|MUST|RO_LOCAL|x`n",'')}
    if($mode -eq 'unexpected'){$client+="R|gamma|*|MUST|RO_LOCAL|x`n"}
    if($mode -eq 'broken'){$client+="R|alpha|*|MUST|RO_LOCAL|x`n"}
    $canonicalPath=Join-Path $harness 'rules\BOOTSTRAP.lrf'; $lrfPath=Join-Path $pi 'rules\BOOTSTRAP.lrf';$entryPath=Join-Path $pi 'AGENTS.md'
    Set-Utf8NoBom $canonicalPath $canonical;Set-Utf8NoBom $lrfPath $client
    Set-Utf8NoBom $entryPath ('READ '+$lrfPath.Replace('\','/'))
    $ids=@('alpha','beta');$allowed=@()
    if($mode -eq 'allowed'){$ids=@('alpha');$allowed=@('beta')}
    if($mode -eq 'unexpected'){$ids+=@('gamma')}
    $manifest=[ordered]@{schemaVersion=1;canonical='{HarnessRoot}\rules\BOOTSTRAP.lrf';canonicalSha256=(Get-FileHash $canonicalPath).Hash;entries=@(
        [ordered]@{name='pi';kind='Pi';required=$true;entry='{UserHome}\.pi\agent\AGENTS.md';chain=@(
            [ordered]@{path='{UserHome}\.pi\agent\AGENTS.md';kind='entry';sha256=(Get-FileHash $entryPath).Hash;contains='{UserHomeForward}/.pi/agent/rules/BOOTSTRAP.lrf';ids=@();allowedDifferenceIds=@()},
            [ordered]@{path='{UserHome}\.pi\agent\rules\BOOTSTRAP.lrf';kind='lrf';sha256=(Get-FileHash $lrfPath).Hash;ids=$ids;allowedDifferenceIds=$allowed}
        )}
    )}
    $manifestPath=Join-Path $harness 'rules\client-distribution.json';Set-Utf8NoBom $manifestPath ($manifest|ConvertTo-Json -Depth 10)
    [pscustomobject]@{Root=$root;Harness=$harness;UserRoot=$homeRoot;Manifest=$manifestPath}
}
function Invoke-Fixture($fixture,[switch]$Json) {
    $args=@('-NoProfile','-File',$script:Doctor,'-ManifestPath',$fixture.Manifest,'-UserHome',$fixture.UserRoot)
    if($Json){$args+='-Json'}
    $output=& pwsh.exe @args 2>&1
    [pscustomobject]@{ExitCode=$LASTEXITCODE;Output=@($output)}
}
Describe 'Pi distribution doctor' {
    foreach($case in @(@('exact',0,'Exact'),@('allowed',0,'AllowedDifference'),@('unexpected',1,'UnexpectedDifference'),@('broken',1,'UnexpectedDifference'))){
        It "classifies $($case[0]) without writes" {
            $f=New-Fixture $case[0]
            try{$before=@(Get-ChildItem $f.Root -Recurse -File|ForEach-Object{(Get-FileHash $_.FullName).Hash}) -join '|';$r=Invoke-Fixture $f -Json;$r.ExitCode|Should Be $case[1];(($r.Output -join '')|ConvertFrom-Json).Results[0].Classification|Should Be $case[2];(@(Get-ChildItem $f.Root -Recurse -File|ForEach-Object{(Get-FileHash $_.FullName).Hash}) -join '|')|Should Be $before}finally{Remove-Item $f.Root -Recurse -Force}
        }
    }
    It 'rejects payload drift with unchanged IDs and updated hash' {
        $f=New-Fixture
        try{$p=Join-Path $f.UserRoot '.pi\agent\rules\BOOTSTRAP.lrf';Set-Utf8NoBom $p ((Get-Content $p -Raw).Replace('RO_LOCAL|x','RO_LOCAL|changed'));$m=Get-Content $f.Manifest -Raw|ConvertFrom-Json;$m.entries[0].chain[1].sha256=(Get-FileHash $p).Hash;Set-Utf8NoBom $f.Manifest ($m|ConvertTo-Json -Depth 10);$r=Invoke-Fixture $f -Json;$r.ExitCode|Should Be 1;(($r.Output -join '')|ConvertFrom-Json).Results[0].Classification|Should Be 'UnexpectedDifference'}finally{Remove-Item $f.Root -Recurse -Force}
    }
    It 'rejects broken entry references' {
        $f=New-Fixture
        try{$p=Join-Path $f.UserRoot '.pi\agent\AGENTS.md';Set-Utf8NoBom $p 'READ wrong';$m=Get-Content $f.Manifest -Raw|ConvertFrom-Json;$m.entries[0].chain[0].sha256=(Get-FileHash $p).Hash;Set-Utf8NoBom $f.Manifest ($m|ConvertTo-Json -Depth 10);$r=Invoke-Fixture $f -Json;$r.ExitCode|Should Be 1;(($r.Output -join '')|ConvertFrom-Json).Results[0].Classification|Should Be 'EntryMismatch'}finally{Remove-Item $f.Root -Recurse -Force}
    }
    It 'accepts absent optional agy entry' {
        $f=New-Fixture
        try{$m=Get-Content $f.Manifest -Raw|ConvertFrom-Json;$m.entries[0].required=$false;$m.entries[0].name='agy';$m.entries[0].kind='Agy';$m.entries[0].entry='{UserHome}\.agy\AGENTS.md';$m.entries[0].chain[0].path=$m.entries[0].entry;Set-Utf8NoBom $f.Manifest ($m|ConvertTo-Json -Depth 10);$r=Invoke-Fixture $f -Json;$r.ExitCode|Should Be 0;(($r.Output -join '')|ConvertFrom-Json).Results[0].Classification|Should Be 'NotConfigured'}finally{Remove-Item $f.Root -Recurse -Force}
    }
    It 'fails closed on invalid manifest' {
        $f=New-Fixture
        try{$m=Get-Content $f.Manifest -Raw|ConvertFrom-Json;$m.schemaVersion=2;Set-Utf8NoBom $f.Manifest ($m|ConvertTo-Json -Depth 10);$r=Invoke-Fixture $f -Json;$r.ExitCode|Should Be 2;(($r.Output -join '')|ConvertFrom-Json).Passed|Should Be $false}finally{Remove-Item $f.Root -Recurse -Force}
    }
}
