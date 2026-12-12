[CmdletBinding()]
param(
  [string]$HomePath = $HOME,
  [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$homeFull = [IO.Path]::GetFullPath($HomePath)
$pi = Join-Path $homeFull '.pi/agent'
$gem = Join-Path $homeFull '.gemini'

function Resolve-Existing([string]$Path) {
  $item = Get-Item -LiteralPath $Path -Force
  if ($item.LinkType -and $item.Target) {
    $target = [string]$item.Target
    if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path (Split-Path -Parent $item.FullName) $target }
    return [IO.Path]::GetFullPath($target).TrimEnd([IO.Path]::DirectorySeparatorChar)
  }
  return [IO.Path]::GetFullPath($item.FullName).TrimEnd([IO.Path]::DirectorySeparatorChar)
}
function Add-Link([string]$Target, [string]$Link) {
  $Target = [IO.Path]::GetFullPath($Target)
  if (Test-Path -LiteralPath $Link) {
    try {
      if ((Resolve-Existing $Link) -ieq $Target.TrimEnd([IO.Path]::DirectorySeparatorChar)) { Write-Host "OK existing link $Link"; return }
    } catch { }
    throw "CONFLICT (preserved): $Link"
  }
  if (-not (Test-Path -LiteralPath $Target)) { throw "MISSING SOURCE: $Target" }
  if ($DryRun) { Write-Host "WOULD LINK $Link -> $Target"; return }
  $parent = Split-Path -Parent $Link
  [void](New-Item -ItemType Directory -Path $parent -Force)
  $item = Get-Item -LiteralPath $Target
  New-Item -ItemType SymbolicLink -Path $Link -Target $Target | Out-Null
  Write-Host "LINK $Link -> $Target"
}
$failed = $false
foreach ($name in @('README-forLLM.md','POLYGLYPH.md','POLYGLYPH.core.md','AGENTS.md','HARDWARE.md','rules','agents','skills','scripts','etl','evaluation','persona')) {
  try { Add-Link (Join-Path $root $name) (Join-Path $pi $name) } catch { [Console]::Error.WriteLine($_); $failed = $true }
  try { Add-Link (Join-Path $root $name) (Join-Path $gem $name) } catch { [Console]::Error.WriteLine($_); $failed = $true }
}
foreach ($pair in @(@((Join-Path $root 'AGENTS.md'),(Join-Path $gem 'GEMINI.md')), @((Join-Path $root 'agents'),(Join-Path $gem 'subagents')))) {
  try { Add-Link $pair[0] $pair[1] } catch { [Console]::Error.WriteLine($_); $failed = $true }
}
if ($failed) { exit 1 }
