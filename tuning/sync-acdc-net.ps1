#requires -Version 7.0
<# SYSTEM/Session-0 safe. Unknown AC status leaves RSC unchanged.
   No WinForms, desktop session, CIM battery query, profile or personal identifiers.
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$DryRun)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($DryRun) { Write-Output 'DryRun: ACLineStatus=1 -> RSC disabled; ACLineStatus=0 -> RSC enabled; unknown -> unchanged.'; return }
if (-not $PSCmdlet.ShouldProcess('TCP global RSC', 'Synchronize with AC/DC power source')) { return }
if (-not ('WinLaptopTuning.NativePower' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace WinLaptopTuning {
    [StructLayout(LayoutKind.Sequential)]
    public struct SYSTEM_POWER_STATUS {
        public byte ACLineStatus;
        public byte BatteryFlag;
        public byte BatteryLifePercent;
        public byte SystemStatusFlag;
        public uint BatteryLifeTime;
        public uint BatteryFullLifeTime;
    }
    public static class NativePower {
        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS status);
    }
}
'@
}
$status = [WinLaptopTuning.SYSTEM_POWER_STATUS]::new()
if (-not [WinLaptopTuning.NativePower]::GetSystemPowerStatus([ref]$status)) {
    throw [ComponentModel.Win32Exception]::new([Runtime.InteropServices.Marshal]::GetLastWin32Error(), 'GetSystemPowerStatus failed.')
}
if ($status.ACLineStatus -eq 1) { $rsc = 'disabled' }
elseif ($status.ACLineStatus -eq 0) { $rsc = 'enabled' }
else { Write-Warning "Unknown ACLineStatus ($($status.ACLineStatus)); RSC left unchanged."; return }
$netsh = Join-Path $env:SystemRoot 'System32\netsh.exe'
$output = & $netsh int tcp set global "rsc=$rsc" 2>&1
if ($LASTEXITCODE -ne 0) { throw "netsh RSC sync failed ($LASTEXITCODE): $output" }
Write-Verbose "ACLineStatus=$($status.ACLineStatus); RSC=$rsc"
