#requires -Version 5.1
#requires -RunAsAdministrator
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Apply','Rollback','RecoverSSH')][string]$Mode)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Join-Path $env:ProgramFiles 'Mlx90-Recovery-20261216'
if ($PSScriptRoot -ne $root) {throw 'Run from the protected recovery directory only'}
$power="$env:SystemRoot\System32\powercfg.exe"
$sshd="$env:SystemRoot\System32\OpenSSH\sshd.exe"
$base='8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$copy='77c72994-192e-493d-b58e-d3458523c1f2'
$nicId=[guid]'4DAEB827-7B56-4538-BC8F-5C2DBE9FABC1'
$tcp='HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'
$settings=[ordered]@{'*RSS'=1;'*IPChecksumOffloadIPv4'=3;'*TCPUDPChecksumOffloadIPv4'=3;'*LsoV2IPv4'=1;'*LsoV2IPv6'=1;'*ReceiveBuffers'=1024}
$baseline=@{'*RSS'=0;'*IPChecksumOffloadIPv4'=0;'*TCPUDPChecksumOffloadIPv4'=0;'*LsoV2IPv4'=0;'*LsoV2IPv6'=0;'*ReceiveBuffers'=512}
function Log([string]$msg){Add-Content -LiteralPath "$root\status.txt" -Encoding UTF8 -Value ("$(Get-Date -Format o) $msg")}
function Check($ok,[string]$what){if (!$ok){throw "Check failed: $what"}}
function Power([string[]]$cmd){$result=& $power @cmd; Check ($LASTEXITCODE -eq 0) "powercfg $($cmd[0])"; $result}
function Indices($id,$group,$setting){
    $out=Power @('/qh',$id,$group,$setting)
    $m=[regex]::Matches(($out -join "`n"),'0x[0-9a-fA-F]{8}')
    Check ($m.Count -ge 2) $setting
    @([convert]::ToInt32($m[$m.Count-2].Value,16),[convert]::ToInt32($m[$m.Count-1].Value,16))
}
function Adapter {
    $a=@(Get-NetAdapter | Where-Object {[guid]$_.InterfaceGuid -eq $nicId})
    Check ($a.Count -eq 1 -and $a[0].InterfaceDescription -eq 'Mellanox ConnectX-4 Lx Ethernet Adapter #2') 'NIC identity'
    $a[0]
}
function Properties {Get-NetAdapterAdvancedProperty -Name (Adapter).Name -AllProperties}
function Value($props,$key){$p=@($props|Where-Object RegistryKeyword -eq $key); Check ($p.Count -eq 1 -and $p[0].RegistryValue.Count -eq 1) $key; [int]$p[0].RegistryValue[0]}
function SetNic($key,$v){
    $item=@(Properties|Where-Object RegistryKeyword -eq $key)
    Check ($item.Count -eq 1) "unique $key"
    Set-NetAdapterAdvancedProperty -InputObject $item[0] -RegistryValue ([string]$v) -NoRestart -Confirm:$false
    Check ((Value (Properties) $key) -eq $v) "saved $key"
}
function RestartMlx {
    $a=Adapter
    if($a.Status -eq 'Disabled'){Enable-NetAdapter -Name $a.Name -Confirm:$false}
    else {Restart-NetAdapter -Name $a.Name -Confirm:$false}
    $end=(Get-Date).AddSeconds(75)
    do {
        Start-Sleep -Seconds 3
        $a=Adapter
        if($a.Status -ne 'Up' -or $a.ReceiveLinkSpeed -lt 10000000000){continue}
        $ip=@(Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -AddressState Preferred -ErrorAction SilentlyContinue | Where-Object IPAddress -notlike '169.254.*')
        $route=@(Get-NetRoute -InterfaceIndex $a.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)
        $tail=@(Get-NetAdapter | Where-Object {$_.InterfaceDescription -eq 'Tailscale Tunnel' -and $_.Status -eq 'Up'})
        if($ip.Count -and $route.Count -and $tail.Count){Log 'MLX link 10G, IPv4, default route, Tailscale interface up'; return}
    } while((Get-Date) -lt $end)
    throw 'MLX route timeout'
}
function Mark($stage){New-Item -ItemType File -Path "$root\$stage.pending"|Out-Null}
function Undo($stage){
    $flag="$root\$stage.pending"
    if(!(Test-Path -LiteralPath $flag)){return}
    switch($stage){
        'Network' {
            $errors=@()
            foreach($k in $settings.Keys){
                try {if((Value (Properties) $k) -ne $baseline[$k]){SetNic $k $baseline[$k]}}
                catch {$errors+=$k}
            }
            try {Set-NetOffloadGlobalSetting -TaskOffload Disabled -Confirm:$false}
            catch {$errors+='runtime'}
            Set-ItemProperty -LiteralPath $tcp -Name DisableTaskOffload -Value 1 -Type DWord
            RestartMlx
            Check ($errors.Count -eq 0 -and (Get-ItemPropertyValue $tcp DisableTaskOffload) -eq 1 -and (Get-NetOffloadGlobalSetting).TaskOffload -eq 'Disabled') 'restore TCP'
        }
        'Power' {
            $active=Power @('/getactivescheme')
            if($active -match $copy){Power @('/setactive',$base)|Out-Null}
            if((Power @('/list')) -match $copy){Power @('/delete',$copy)|Out-Null}
        }
        'SSH' {
            if((Get-Service sshd).Status -ne 'Stopped'){Stop-Service sshd -ErrorAction Stop}
            Set-Service sshd -StartupType Manual
            Check ((Get-Service sshd).Status -eq 'Stopped' -and (Get-Service sshd).StartType -eq 'Manual') 'restore sshd'
        }
    }
    Rename-Item -LiteralPath $flag -NewName "$stage.restored"
    Log "$stage RESTORED"
}
function NewServerIdentity {
    $dir=Join-Path $env:ProgramData 'ssh'
    $key=Join-Path $dir 'ssh_host_ed25519_key'
    $gen="$env:SystemRoot\System32\OpenSSH\ssh-keygen.exe"
    Check (!((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) 'ssh directory'
    $existing=@(Get-ChildItem -LiteralPath $dir -Force | Where-Object Name -like 'ssh_host_*_key*')
    Check ($existing.Count -eq 0) 'existing key material; no overwrite'
    $hk=@(Select-String -LiteralPath "$dir\sshd_config" -Pattern '^\s*HostKey\s+' | ForEach-Object Line)
    Check ($hk.Count -eq 1 -and $hk[0] -match '^\s*HostKey\s+__PROGRAMDATA__/ssh/ssh_host_ed25519_key\s*$') 'configured identity'
    $stage=Join-Path $root 'identity'
    New-Item -ItemType Directory -Path $stage|Out-Null
    $acl=Get-Acl -LiteralPath $stage
    $acl.SetSecurityDescriptorSddlForm('O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)')
    Set-Acl -LiteralPath $stage -AclObject $acl
    $tmp=Join-Path $stage 'ssh_host_ed25519_key'
    & $gen -q -t ed25519 -N '""' -C 'Windows-OpenSSH' -f $tmp
    Check ($LASTEXITCODE -eq 0) 'ed25519 generation'
    $acl=Get-Acl -LiteralPath $tmp
    $acl.SetSecurityDescriptorSddlForm('O:BAG:BAD:P(A;;FA;;;SY)(A;;FA;;;BA)')
    Set-Acl -LiteralPath $tmp -AclObject $acl
    [IO.File]::Move($tmp,$key)
    [IO.File]::Move("$tmp.pub","$key.pub")
    $security=Get-Acl -LiteralPath $key
    Check ($security.AreAccessRulesProtected -and $security.GetOwner([Security.Principal.SecurityIdentifier]).Value -eq 'S-1-5-32-544') 'private ACL'
    $ids=@($security.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])|ForEach-Object {$_.IdentityReference.Value})
    Check ($ids.Count -eq 2 -and $ids -contains 'S-1-5-18' -and $ids -contains 'S-1-5-32-544') 'private ACL principals'
    $pub=& $gen -lf "$key.pub" -E sha256
    Check ($LASTEXITCODE -eq 0 -and $pub -match 'SHA256:[A-Za-z0-9+/]{43}') 'public fingerprint'
    Log "SSH new ED25519 public fingerprint $($Matches[0])"
}
function EnableSSH {
    $svc=Get-CimInstance Win32_Service -Filter "Name='sshd'"
    Check ($svc.State -eq 'Stopped' -and $svc.StartMode -eq 'Manual' -and $svc.PathName.Trim('"') -eq $sshd) 'sshd baseline'
    Check (!(Get-NetTCPConnection -State Listen|Where-Object LocalPort -eq 90)) 'port free'
    if($Mode -eq 'RecoverSSH'){
        Check ((Test-Path "$root\sshd.xml") -and !(Test-Path "$root\SSH.pending")) 'SSH backup'
        NewServerIdentity
    } else {$svc | Select-Object State,StartMode,PathName | Export-Clixml "$root\sshd.xml"}
    & $sshd -t 2>"$root\sshd-check.txt"
    Check ($LASTEXITCODE -eq 0) 'sshd -t'
    $cfg=& $sshd -T 2>>"$root\sshd-check.txt"
    Check ($LASTEXITCODE -eq 0 -and (($cfg -match '^port ') -join ',') -eq 'port 90') 'port 90'
    $ts=@(Get-NetAdapter | Where-Object {$_.InterfaceDescription -eq 'Tailscale Tunnel' -and $_.Status -eq 'Up'})
    Check ($ts.Count -eq 1) 'Tailscale'
    $ip=(Get-NetIPAddress -InterfaceIndex $ts[0].ifIndex -AddressFamily IPv4 -AddressState Preferred).IPAddress
    $rules=Get-NetFirewallRule -PolicyStore ActiveStore -Enabled True -Direction Inbound -Action Allow | Where-Object DisplayName -eq 'Tailscale-In'
    Check (@($rules|Get-NetFirewallAddressFilter|ForEach-Object LocalAddress) -contains $ip) 'Tailscale-In'
    Mark SSH
    Set-Service sshd -StartupType Automatic
    Start-Service sshd
    (Get-Service sshd).WaitForStatus('Running',[timespan]::FromSeconds(12))
    $pidSsh=(Get-CimInstance Win32_Service -Filter "Name='sshd'").ProcessId
    $ports=@(Get-NetTCPConnection -State Listen -OwningProcess $pidSsh)
    Check ($pidSsh -gt 0 -and $ports.LocalPort -contains 90 -and !($ports|Where-Object LocalPort -ne 90)) 'listener'
    $client=New-Object Net.Sockets.TcpClient
    try {
        $task=$client.ConnectAsync([string]$ip,90); Check ($task.Wait(4000)) 'connect'
        $client.ReceiveTimeout=4000
        $stream=$client.GetStream(); $buf=New-Object byte[] 255; $len=0
        while($len -lt 8){$n=$stream.Read($buf,$len,255-$len); Check ($n -gt 0) 'banner EOF'; $len+=$n}
        Check ([Text.Encoding]::ASCII.GetString($buf,0,$len).StartsWith('SSH-2.0-')) 'banner'
    } finally {$client.Dispose()}
    Log 'SSH PASS Automatic, TCP90, Tailscale local banner; no firewall/auth edits'
}
function TunePower {
    Check ((Power @('/getactivescheme')) -match $base) 'active plan'
    Check (!((Power @('/list')) -match $copy)) 'duplicate GUID free'
    $e=Indices $base SUB_PROCESSOR PERFEPP; $d=Indices $base SUB_DISK DISKIDLE
    Check ($e[0] -eq 10 -and $d[0] -eq 1200) 'AC baseline'
    Power @('/export',"$root\original.pow",$base)|Out-Null
    Check ((Get-Item "$root\original.pow").Length -gt 0) 'power backup'
    Mark Power
    Power @('/duplicatescheme',$base,$copy)|Out-Null
    Power @('/changename',$copy,'MLX ONNX Gaming AC')|Out-Null
    Power @('/setacvalueindex',$copy,'SUB_PROCESSOR','PERFEPP','0')|Out-Null
    Power @('/setacvalueindex',$copy,'SUB_DISK','DISKIDLE','0')|Out-Null
    Power @('/setactive',$copy)|Out-Null
    Check ((Power @('/getactivescheme')) -match $copy) 'active copy'
    Check (((Indices $copy SUB_PROCESSOR PERFEPP) -join ',') -eq "0,$($e[1])") 'EPP'
    Check (((Indices $copy SUB_DISK DISKIDLE) -join ',') -eq "0,$($d[1])") 'disk'
    Log 'Power PASS AC EPP=0 disk=0 DC preserved'
}
function StageNetwork {
    $a=Adapter; Check ($a.Status -eq 'Up') 'link'
    $props=Properties
    $props|Select-Object InterfaceDescription,RegistryKeyword,RegistryValue | Export-Clixml "$root\adapter.xml"
    foreach($k in $settings.Keys){Check ((Value $props $k) -eq $baseline[$k]) "baseline $k"}
    Check ((Get-NetOffloadGlobalSetting).TaskOffload -eq 'Disabled') 'offload baseline'
    Check ($a.ReceiveLinkSpeed -eq 10000000000 -and (Get-NetRoute -InterfaceIndex $a.ifIndex -DestinationPrefix '0.0.0.0/0')) 'default route'
    Check ((Get-ItemPropertyValue $tcp DisableTaskOffload) -eq 1 -and (Get-Item $tcp).GetValueKind('DisableTaskOffload') -eq 'DWord') 'TCP baseline'
    @('Windows Registry Editor Version 5.00','','[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters]','"DisableTaskOffload"=dword:00000001','')|Set-Content "$root\original.reg" -Encoding Unicode
    Mark Network
    foreach($k in $settings.Keys){SetNic $k $settings[$k]}
    Set-NetOffloadGlobalSetting -TaskOffload Enabled -Confirm:$false
    Set-ItemProperty -LiteralPath $tcp -Name DisableTaskOffload -Value 0 -Type DWord
    Log 'Network settings saved; restarting MLX only'
    RestartMlx
    Check ((Get-ItemPropertyValue $tcp DisableTaskOffload) -eq 0 -and (Get-NetOffloadGlobalSetting).TaskOffload -eq 'Enabled') 'TCP offload'
    $a=Adapter; $rss=$a|Get-NetAdapterRss; $lso=$a|Get-NetAdapterLso; $cs=$a|Get-NetAdapterChecksumOffload
    Check ($rss.Enabled -and $rss.NumberOfReceiveQueues -gt 1) 'RSS runtime'
    Check ($lso.IPv4Enabled -and $lso.IPv6Enabled) 'LSO runtime'
    Check ($cs.IpIPv4Enabled -eq 'RxTxEnabled' -and $cs.TcpIPv4Enabled -eq 'RxTxEnabled' -and $cs.UdpIPv4Enabled -eq 'RxTxEnabled') 'IPv4 checksum runtime'
    Log 'Network PASS RSS, IPv4 checksums, LSOv2, RX buffers 1024'
}
Set-Location -LiteralPath $root
$failed=$false
if($Mode -eq 'Rollback'){
    foreach($s in 'Network','Power','SSH'){try{Undo $s}catch{Log "RESTORE FAILED $s line=$($_.InvocationInfo.ScriptLineNumber)"; $failed=$true}}
} else {
    if($Mode -eq 'Apply'){
        New-Item -ItemType File -Path "$root\started"|Out-Null
        $stages=@('SSH','Power','Network')
    } else {$stages=@('SSH')}
    foreach($s in $stages){
        try {
            Log "$s BEGIN"
            switch($s){'SSH'{EnableSSH} 'Power'{TunePower} 'Network'{StageNetwork}}
        } catch {
            $failed=$true
            Log "$s FAILED line=$($_.InvocationInfo.ScriptLineNumber) id=$($_.FullyQualifiedErrorId) stack=$($_.ScriptStackTrace)"
            try {Undo $s} catch {Log "RESTORE FAILED $s line=$($_.InvocationInfo.ScriptLineNumber)"; break}
        }
    }
}
if($failed){Log "$Mode PARTIAL"; exit 1}
Log "$Mode COMPLETE"; exit 0
