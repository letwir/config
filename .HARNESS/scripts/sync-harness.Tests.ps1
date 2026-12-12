$syncScript=Join-Path $PSScriptRoot 'sync-harness.ps1'
$pwshPath=(Get-Process -Id $PID).Path
function New-SyncFixture {
    $root=Join-Path ([IO.Path]::GetTempPath()) ('sync-pi-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path (Join-Path $root '.harness\skills\shared'),(Join-Path $root '.pi\agent\skills\shared')|Out-Null
    Set-Content (Join-Path $root '.harness\skills\shared\a.txt') destination
    Set-Content (Join-Path $root '.pi\agent\skills\shared\a.txt') source
    $root
}
function Run-Sync([string]$root,[object[]]$Options) {
    $null=& $pwshPath -NoProfile -File $syncScript -UserHome $root @Options 2>&1
    [int]$LASTEXITCODE
}
function Snapshot([string]$root) {
    $rows=@();$pending=[Collections.Generic.Queue[string]]::new();$pending.Enqueue($root)
    while($pending.Count){foreach($p in Get-ChildItem -LiteralPath $pending.Dequeue() -Force){
        $link=[bool]($p.Attributes -band [IO.FileAttributes]::ReparsePoint)
        $rows+=($p.FullName.Substring($root.Length)+'|'+$link+'|'+$(if($link){$p.Target}elseif(!$p.PSIsContainer){(Get-FileHash $p.FullName).Hash}))
        if($p.PSIsContainer -and !$link){$pending.Enqueue($p.FullName)}
    }}
    ($rows|Sort-Object) -join "`n"
}
Describe 'Pi-only synchronization health' {
    foreach($case in @('healthy','missing-target','wrong-junction','regular-directory','missing-binary')){
        It "checks $case" {
            $root=New-SyncFixture
            try{
                $target=Join-Path $root '.pi\agent\skills';Remove-Item $target -Recurse -Force
                $skills=Join-Path $root '.harness\skills';New-Item -ItemType Directory (Join-Path $skills 'llm-memory')|Out-Null
                if($case -ne 'missing-binary'){New-Item -ItemType File (Join-Path $skills 'llm-memory\llm-mem.exe')|Out-Null}
                if($case -eq 'regular-directory'){New-Item -ItemType Directory $target|Out-Null}
                elseif($case -ne 'missing-target'){
                    $dest=$skills;if($case -eq 'wrong-junction'){$dest=Join-Path $root 'wrong';New-Item -ItemType Directory $dest|Out-Null}
                    New-Item -ItemType Junction -Path $target -Target $dest|Out-Null
                }
                (Run-Sync $root @('-Check'))|Should Be $(if($case -eq 'healthy'){0}else{1})
                if($case -eq 'healthy'){$result=. $syncScript -UserHome $root -Check -PassThru;$result.Healthy|Should Be $true;@($result.Results).Count|Should Be 4}
            }finally{Remove-Item $root -Recurse -Force}
        }
    }
}
Describe 'Pi-only consolidation and restore' {
    foreach($mode in @('Junction','Copy')){
        It "WhatIf in $mode mode preserves all files including retired-client sentinel" {
            $root=New-SyncFixture
            try{
                New-Item -ItemType Directory -Force (Join-Path $root 'retired-client\skills')|Out-Null
                $before=Snapshot $root
                (Run-Sync $root @('-Consolidate','-LinkSkills','-Mode',$mode,'-ConflictPolicy','PreferSource','-WhatIf'))|Should Be 0
                (Snapshot $root)|Should Be $before
            }finally{Remove-Item $root -Recurse -Force}
        }
    }
    It 'preview never creates a missing SSOT' {
        $root=New-SyncFixture
        try{Remove-Item (Join-Path $root '.harness\skills') -Recurse -Force;(Run-Sync $root @('-Consolidate','-WhatIf'))|Should Be 0;(Test-Path (Join-Path $root '.harness\skills'))|Should Be $false}finally{Remove-Item $root -Recurse -Force}
    }
    It 'conflict Fail stops default pipeline without any writes' {
        $root=New-SyncFixture
        try{$before=Snapshot $root;(Run-Sync $root @())|Should Be 1;(Snapshot $root)|Should Be $before}finally{Remove-Item $root -Recurse -Force}
    }
    It 'conflict Fail reports all conflicts without manifests' {
        $root=New-SyncFixture
        try{
            Set-Content (Join-Path $root '.harness\skills\shared\b.txt') old;Set-Content (Join-Path $root '.pi\agent\skills\shared\b.txt') new
            $before=Snapshot $root;(Run-Sync $root @('-Consolidate'))|Should Be 1;(Snapshot $root)|Should Be $before
        }finally{Remove-Item $root -Recurse -Force}
    }
    It 'PreferSource records manifest and Force restores pre-run files after drift' {
        $root=New-SyncFixture
        try{
            (Run-Sync $root @('-Consolidate','-ConflictPolicy','PreferSource'))|Should Be 0
            $file=Join-Path $root '.harness\skills\shared\a.txt';(Get-Content $file -Raw).Trim()|Should Be source
            $manifest=(Get-ChildItem (Join-Path $root '.harness\manifests') -Filter '*.json'|Select-Object -First 1).FullName
            $m=Get-Content $manifest -Raw|ConvertFrom-Json;$m.Status|Should Be Applied;@($m.Conflicts).Count|Should Be 1
            Set-Content $file drift;(Run-Sync $root @('-RestoreManifest',$manifest))|Should Be 1
            (Run-Sync $root @('-RestoreManifest',$manifest,'-Force'))|Should Be 0;(Get-Content $file -Raw).Trim()|Should Be destination
        }finally{Remove-Item $root -Recurse -Force}
    }
    It 'PreferDestination preserves destination content' {
        $root=New-SyncFixture
        try{(Run-Sync $root @('-Consolidate','-ConflictPolicy','PreferDestination'))|Should Be 0;(Get-Content (Join-Path $root '.harness\skills\shared\a.txt') -Raw).Trim()|Should Be destination}finally{Remove-Item $root -Recurse -Force}
    }
    It 'records incomplete manifest on deterministic partial failure' {
        $root=New-SyncFixture
        try{
            (Run-Sync $root @('-Consolidate','-ConflictPolicy','PreferSource','-TestFailAfter','1'))|Should Be 1
            $manifest=Get-ChildItem (Join-Path $root '.harness\manifests') -Filter '*.json'|Select-Object -First 1
            $m=Get-Content $manifest.FullName -Raw|ConvertFrom-Json;$m.Status|Should Be Partial;$m.Completed|Should Be $false
        }finally{Remove-Item $root -Recurse -Force}
    }
    It 'seeds memory utility only from injected Pi source with matching hash' {
        $root=New-SyncFixture
        try{
            $src=Join-Path $root '.pi\agent\skills\llm-memory';New-Item -ItemType Directory $src|Out-Null
            $bin=Join-Path $src 'llm-mem.exe';[IO.File]::WriteAllBytes($bin,[byte[]](1,2,3,4))
            (Run-Sync $root @('-Consolidate','-ConflictPolicy','PreferSource'))|Should Be 0
            (Get-FileHash (Join-Path $root '.harness\skills\llm-memory\llm-mem.exe')).Hash|Should Be (Get-FileHash $bin).Hash
        }finally{Remove-Item $root -Recurse -Force}
    }
}
