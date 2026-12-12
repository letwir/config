[CmdletBinding(DefaultParameterSetName = 'InlineHandoff')]
param(
    [Parameter(Mandatory)]
    [string]$Profile,

    [Parameter(Mandatory, ParameterSetName = 'InlineHandoff')]
    [string]$Handoff,

    [Parameter(Mandatory, ParameterSetName = 'FileHandoff')]
    [string]$HandoffFile,

    [string]$WorkingDirectory = (Get-Location).Path,

    [switch]$ReadOnly,

    [ValidateRange(10, 3600)]
    [int]$TimeoutSeconds = 300,

    [string]$HarnessRoot,

    [string]$PiExecutable,

    [string[]]$PiPrefixArgs = @(),

    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:ExpectedPolyglyphHeader = @(
    '@meta=text/POLYGLYPH×SIGMA/1',
    '@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true',
    '@authority=SIGMA/1+routed-LRF-only;PG=representation-only',
    '@decode_failure=STOP;unknown=preserve;action=blocked;ask=true'
)

$script:AllowedProfiles = @{
    'worker-easy'     = @{ Kind = 'worker';   Model = 'openai-codex/gpt-6-luna';  Thinking = 'low';    Tools = 'read,bash,edit,write' }
    'worker-medium'   = @{ Kind = 'worker';   Model = 'openai-codex/gpt-6-luna';  Thinking = 'medium'; Tools = 'read,bash,edit,write' }
    'worker-hard'     = @{ Kind = 'worker';   Model = 'openai-codex/gpt-6.1-sol'; Thinking = 'high';   Tools = 'read,bash,edit,write' }
    'attacker-low'    = @{ Kind = 'attacker'; Model = 'openai-codex/gpt-6-luna';  Thinking = 'low';    Tools = 'read' }
    'attacker-medium' = @{ Kind = 'attacker'; Model = 'openai-codex/gpt-6.1-sol'; Thinking = 'high';   Tools = 'read' }
}

function Write-ResultJson {
    param(
        [hashtable]$Payload,
        [int]$ExitCode
    )
    $Payload | ConvertTo-Json -Depth 8 -Compress
    exit $ExitCode
}

function Fail-Result {
    param(
        [string]$Reason,
        [string]$Detail,
        [hashtable]$Extra = @{}
    )
    $payload = [ordered]@{
        schema           = 'pi-worker-result/v1'
        profile          = $Profile
        effective_status = 'FAILED'
        failure_reason   = $Reason
        detail           = $Detail
        model_verified   = $false
        handoff_verified = $false
    }
    foreach ($k in $Extra.Keys) {
        $payload[$k] = $Extra[$k]
    }
    Write-ResultJson -Payload $payload -ExitCode 1
}

function Assert-SafePathInsideRoot {
    param(
        [string]$Root,
        [string]$Candidate
    )
    $fullRoot = [IO.Path]::GetFullPath($Root).TrimEnd('\')
    $fullCandidate = [IO.Path]::GetFullPath($Candidate)
    if (-not ($fullCandidate.Equals($fullRoot, [StringComparison]::OrdinalIgnoreCase) -or $fullCandidate.StartsWith($fullRoot + '\', [StringComparison]::OrdinalIgnoreCase))) {
        throw "path_escape: $fullCandidate"
    }
    if (-not (Test-Path -LiteralPath $fullCandidate -PathType Leaf)) {
        throw "profile_missing: $fullCandidate"
    }
    $cursor = $fullCandidate
    while (-not [string]::IsNullOrEmpty($cursor)) {
        $item = Get-Item -LiteralPath $cursor -Force
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "reparse_point_forbidden: $cursor"
        }
        $parent = Split-Path -Parent $cursor
        if ([string]::IsNullOrEmpty($parent) -or $parent.Equals($cursor, [StringComparison]::OrdinalIgnoreCase)) { break }
        $cursor = $parent
    }
    return $fullCandidate
}

# Structural enforcement of SUBAGENTS.lrf subagent.invocation-codec; no authority from affect.
$script:TriadPattern = '(?i)^(?:nn|ma|was|rrha) +(?:yea|ki|i|paks|a) +(?:ga|ra|wa|er) +\S.*$'
function Test-Communication {
    param([string]$Text)
    if ($Text.Replace("`r`n", "`n").Contains("`r")) { return $false }
    $count = 0
    $fence = ''
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^( {0,3})(`{3,}|~{3,})(.*)$') {
            $run = $Matches[2]; $info = $Matches[3]
            if ($fence) {
                if ($run[0] -eq $fence[0] -and $run.Length -ge $fence.Length -and -not $info.Trim()) { $fence = '' }
            } elseif ($run[0] -ne [char]96 -or -not $info.Contains([string][char]96)) { $fence = $run }
            continue
        }
        if (-not $fence -and $line -match $script:TriadPattern) { $count++ }
    }
    return ($count -eq 1 -and -not $fence)
}

function Test-CanonicalHandoff {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) {
        return @{ Valid = $false; Reason = 'empty_handoff' }
    }
    $normalized = $Text -replace "`r`n", "`n"
    if ($normalized.Contains("`r")) {
        return @{ Valid = $false; Reason = 'bare_cr_forbidden' }
    }
    if ($normalized.Length -gt 20000) {
        return @{ Valid = $false; Reason = 'handoff_too_large' }
    }
    $sigmaChar = [char]0x2211
    $openTag = "<$sigmaChar>"
    $closeTag = "</$sigmaChar>"
    $prefix = "[SIGMA/1]`n$openTag`n"
    $suffix = "`n$closeTag"
    if (-not $normalized.StartsWith($prefix, [StringComparison]::Ordinal) -or -not $normalized.EndsWith($suffix, [StringComparison]::Ordinal)) {
        return @{ Valid = $false; Reason = 'invalid_sigma_envelope' }
    }
    if ($normalized.Contains('[/SIGMA/1]')) {
        return @{ Valid = $false; Reason = 'forbidden_sigma_close_tag' }
    }
    if (([regex]::Matches($normalized, [regex]::Escape($openTag)).Count -ne 1) -or
        ([regex]::Matches($normalized, [regex]::Escape($closeTag)).Count -ne 1) -or
        ([regex]::Matches($normalized, '\[SIGMA/1\]').Count -ne 1)) {
        return @{ Valid = $false; Reason = 'duplicate_envelope_marker' }
    }

    $lines = $normalized.Split("`n")
    if ($lines.Length -lt 8) {
        return @{ Valid = $false; Reason = 'incomplete_handoff_fields' }
    }
    $body = @($lines[2..($lines.Length - 2)])
    $reservedPattern = "^(?:\[SIGMA/1\]|SIGMA/1(?::.*)?|$sigmaChar/1: POLYGLYPH|</?[$sigmaChar$([char]0x0393)]>)$"
    foreach ($line in $body) {
        if ($line -match $reservedPattern) {
            return @{ Valid = $false; Reason = 'reserved_wrapper_in_body' }
        }
    }

    if (-not (Test-Communication -Text $normalized) -or $body.Count -lt 2 -or $body[1] -notmatch $script:TriadPattern) {
        return @{ Valid = $false; Reason = 'missing_or_malformed_hymnos_triad' }
    }
    $fields = @('Role:', 'Target:', 'Acceptance:', 'Scope:', 'Known facts:')
    $matchedRows = @()
    foreach ($line in $body) {
        foreach ($field in $fields) {
            if ($line.StartsWith($field, [StringComparison]::Ordinal)) {
                $matchedRows += $line
                break
            }
        }
    }
    if ($matchedRows.Count -ne $fields.Count) {
        return @{ Valid = $false; Reason = 'missing_or_duplicate_required_fields' }
    }
    if ($body[0] -cne $matchedRows[0]) {
        return @{ Valid = $false; Reason = 'role_must_be_first_body_line' }
    }
    for ($i = 0; $i -lt $fields.Count; $i++) {
        $expectedPrefix = $fields[$i] + ' '
        if (-not $matchedRows[$i].StartsWith($expectedPrefix, [StringComparison]::Ordinal)) {
            return @{ Valid = $false; Reason = "field_order_or_spacing_invalid:$($fields[$i])" }
        }
        $val = $matchedRows[$i].Substring($expectedPrefix.Length).Trim()
        if ([string]::IsNullOrWhiteSpace($val)) {
            return @{ Valid = $false; Reason = "empty_field_value:$($fields[$i])" }
        }
    }
    return @{ Valid = $true; Normalized = $normalized }
}

function Read-PiProfile {
    param(
        [string]$Root,
        [string]$ProfileName,
        [hashtable]$ExpectedSpec
    )
    $profilePath = Assert-SafePathInsideRoot -Root $Root -Candidate (Join-Path $Root "agents\pi\$ProfileName.md")
    $bytes = [IO.File]::ReadAllBytes($profilePath)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        throw "profile_bom_forbidden: $profilePath"
    }
    $raw = $script:Utf8NoBom.GetString($bytes)
    $normalized = $raw -replace "`r`n", "`n"
    if ($normalized.Contains("`r")) {
        throw "profile_bare_cr: $profilePath"
    }
    if ($normalized -notmatch "(?s)\A---\n(?<fm>.*?)\n---\n(?<body>.*)\z") {
        throw "profile_frontmatter_invalid: $profilePath"
    }
    $fmText = $Matches['fm']
    $bodyText = $Matches['body']

    $fmMap = @{}
    $defaultReads = @()
    $inDefaultReads = $false
    foreach ($line in $fmText.Split("`n")) {
        if ($inDefaultReads) {
            if ($line -match '^\s+-\s+(.+)$') {
                $defaultReads += $Matches[1].Trim()
                continue
            }
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }
            $inDefaultReads = $false
        }
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -match '^([A-Za-z][A-Za-z0-9]*):(.*)$') {
            $key = $Matches[1]
            $val = $Matches[2].Trim()
            if ($fmMap.ContainsKey($key)) {
                throw "profile_duplicate_key:$key"
            }
            $fmMap[$key] = $val
            if ($key -eq 'defaultReads') {
                $inDefaultReads = $true
            }
        }
    }

    if ($fmMap['name'] -cne $ProfileName) { throw "profile_name_mismatch:$($fmMap['name'])" }
    if ($fmMap['model'] -match '(?i)astra') { throw "astra_route_forbidden:$($fmMap['model'])" }
    if ($fmMap['model'] -cne $ExpectedSpec.Model) { throw "profile_model_mismatch:$($fmMap['model'])" }
    if ($fmMap['thinking'] -cne $ExpectedSpec.Thinking) { throw "profile_thinking_mismatch:$($fmMap['thinking'])" }
    if (-not [string]::IsNullOrWhiteSpace([string]$fmMap['extensions'])) { throw "profile_extensions_must_be_empty" }

    $profileTools = (($fmMap['tools'] -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ','
    if ($profileTools -cne $ExpectedSpec.Tools) { throw "profile_tools_mismatch:$profileTools" }
    if ($ExpectedSpec.Kind -eq 'attacker' -and $profileTools -cne 'read') { throw "attacker_must_be_readonly" }

    $bodyLines = @($bodyText.Split("`n"))
    $idx = 0
    while ($idx -lt $bodyLines.Count -and [string]::IsNullOrWhiteSpace($bodyLines[$idx])) { $idx++ }
    if (($idx + 3) -ge $bodyLines.Count) {
        throw "profile_missing_polyglyph_header"
    }
    for ($h = 0; $h -lt $script:ExpectedPolyglyphHeader.Count; $h++) {
        if ($bodyLines[$idx + $h] -cne $script:ExpectedPolyglyphHeader[$h]) {
            throw "profile_bad_polyglyph_header_line_$h"
        }
    }

    $resolvedReads = @()
    foreach ($entry in $defaultReads) {
        $candidate = $entry
        if ($candidate -match '^C:/Users/[^/]+/\.harness/(.+)$') {
            $rel = $Matches[1] -replace '/', '\'
            $mapped = Join-Path $Root $rel
            if (Test-Path -LiteralPath $mapped -PathType Leaf) {
                $resolvedReads += ($mapped -replace '\\', '/')
                continue
            }
        }
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $resolvedReads += ($candidate -replace '\\', '/')
        }
    }

    return @{
        Path          = $profilePath
        Name          = $ProfileName
        Kind          = $ExpectedSpec.Kind
        Model         = $ExpectedSpec.Model
        Thinking      = $ExpectedSpec.Thinking
        Tools         = $profileTools
        DefaultReads  = $resolvedReads
        PolyglyphBody = ($bodyLines[$idx..($bodyLines.Count - 1)] -join "`n").Trim()
    }
}

function Resolve-PiCommand {
    param(
        [string]$ExplicitExecutable,
        [string[]]$ExplicitPrefixArgs
    )
    if (-not [string]::IsNullOrWhiteSpace($ExplicitExecutable)) {
        return @{ FilePath = $ExplicitExecutable; PrefixArgs = @($ExplicitPrefixArgs) }
    }
    $userHome = [Environment]::GetFolderPath('UserProfile')
    $launcher = Join-Path $userHome '.pi\agent\bin\pi-launcher.js'
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    if ($nodeCmd -and (Test-Path -LiteralPath $launcher -PathType Leaf)) {
        return @{ FilePath = $nodeCmd.Source; PrefixArgs = @($launcher) }
    }
    $piCmd = Get-Command pi -ErrorAction SilentlyContinue
    if ($piCmd) {
        if ($piCmd.Source -like '*.ps1') {
            $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue)
            $shellPath = if ($pwsh) { $pwsh.Source } else { (Get-Command powershell -ErrorAction Stop).Source }
            return @{ FilePath = $shellPath; PrefixArgs = @('-NoProfile', '-File', $piCmd.Source) }
        }
        return @{ FilePath = $piCmd.Source; PrefixArgs = @() }
    }
    throw 'pi_executable_not_found'
}

function Parse-PiJsonOutput {
    param([string]$StdOut)
    $lastAssistant = $null
    $eventCount = 0
    $communicationValid = $true
    foreach ($line in ($StdOut -split "`r?`n")) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrEmpty($trimmed) -or -not $trimmed.StartsWith('{')) { continue }
        try {
            $ev = $trimmed | ConvertFrom-Json -ErrorAction Stop
        } catch {
            continue
        }
        $eventCount++
        $messages = @()
        if ($ev.PSObject.Properties['type'] -and $ev.type -eq 'agent_end' -and $ev.PSObject.Properties['messages']) { $messages = @($ev.messages) }
        elseif ($ev.PSObject.Properties['type'] -and $ev.type -eq 'message_end' -and $ev.PSObject.Properties['message']) { $messages = @($ev.message) }
        foreach ($message in $messages) {
            if ($message -and $message.PSObject.Properties['role'] -and $message.role -eq 'assistant' -and $message.PSObject.Properties['content']) {
                $messageText = (@($message.content | Where-Object { $_.PSObject.Properties['type'] -and $_.type -eq 'text' -and $_.PSObject.Properties['text'] } | ForEach-Object { $_.text }) -join '')
                if (-not [string]::IsNullOrWhiteSpace($messageText) -and -not (Test-Communication -Text $messageText)) { $communicationValid = $false }
            }
        }
        if ($ev.PSObject.Properties['type']) {
            if ($ev.type -eq 'agent_end' -and $ev.PSObject.Properties['messages'] -and $ev.messages) {
                foreach ($msg in $ev.messages) {
                    if ($msg.PSObject.Properties['role'] -and $msg.role -eq 'assistant') {
                        $lastAssistant = $msg
                    }
                }
            } elseif ($ev.type -eq 'message_end' -and $ev.PSObject.Properties['message'] -and $ev.message -and $ev.message.PSObject.Properties['role'] -and $ev.message.role -eq 'assistant') {
                $lastAssistant = $ev.message
            }
        }
    }

    if ($null -eq $lastAssistant) {
        return @{ Found = $false; EventCount = $eventCount }
    }

    $provider = if ($lastAssistant.PSObject.Properties['provider']) { [string]$lastAssistant.provider } else { '' }
    $model = if ($lastAssistant.PSObject.Properties['model']) { [string]$lastAssistant.model } else { '' }
    $thinking = if ($lastAssistant.PSObject.Properties['thinkingLevel']) { [string]$lastAssistant.thinkingLevel } else { '' }
    $stopReason = if ($lastAssistant.PSObject.Properties['stopReason']) { [string]$lastAssistant.stopReason } else { '' }
    $responseId = if ($lastAssistant.PSObject.Properties['responseId']) { [string]$lastAssistant.responseId } else { '' }

    $textParts = @()
    if ($lastAssistant.PSObject.Properties['content'] -and $lastAssistant.content) {
        foreach ($part in $lastAssistant.content) {
            if ($part.PSObject.Properties['type'] -and $part.type -eq 'text' -and $part.PSObject.Properties['text']) {
                $textParts += [string]$part.text
            }
        }
    }
    $finalText = ($textParts -join '').Trim()
    $firstLine = if ([string]::IsNullOrEmpty($finalText)) { '' } else { ($finalText -split "`r?`n")[0].Trim() }
    $rtsMatches = [regex]::Matches($finalText, '(?m)^RTS_STATUS:\s*(SUCCESS|FAILED|ESCALATE)\s*$')
    $rtsStatus = 'UNKNOWN'
    if ($firstLine -match '^RTS_STATUS: (SUCCESS|FAILED|ESCALATE)$' -and $rtsMatches.Count -eq 1) {
        $rtsStatus = $Matches[1]
    }

    return @{
        Found         = $true
        EventCount    = $eventCount
        Provider      = $provider
        Model         = $model
        ThinkingLevel = $thinking
        StopReason    = $stopReason
        ResponseId    = $responseId
        FinalText     = $finalText
        RtsStatus     = $rtsStatus
        CommunicationValid = $communicationValid -and (Test-Communication -Text $finalText)
    }
}

# --- Main ---
if (-not $script:AllowedProfiles.ContainsKey($Profile)) {
    $reason = if ($Profile -match '(?i)astra') { 'astra_profile_forbidden_on_pi_cli' } else { 'unknown_profile' }
    Fail-Result -Reason $reason -Detail "Allowed Pi profiles: worker-easy, worker-medium, worker-hard, attacker-low, attacker-medium. Got: $Profile"
}

if ([string]::IsNullOrWhiteSpace($HarnessRoot)) {
    $HarnessRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
} else {
    $HarnessRoot = [IO.Path]::GetFullPath($HarnessRoot)
}

if (-not (Test-Path -LiteralPath $WorkingDirectory -PathType Container)) {
    Fail-Result -Reason 'working_directory_missing' -Detail "WorkingDirectory does not exist: $WorkingDirectory"
}
$resolvedWorkDir = [IO.Path]::GetFullPath($WorkingDirectory)

try {
    $profileSpec = Read-PiProfile -Root $HarnessRoot -ProfileName $Profile -ExpectedSpec $script:AllowedProfiles[$Profile]
} catch {
    Fail-Result -Reason 'profile_invalid' -Detail $_.Exception.Message
}

$handoffRaw = ''
if ($PSCmdlet.ParameterSetName -eq 'FileHandoff') {
    if (-not (Test-Path -LiteralPath $HandoffFile -PathType Leaf)) {
        Fail-Result -Reason 'handoff_file_missing' -Detail "HandoffFile not found: $HandoffFile"
    }
    $hBytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $HandoffFile).Path)
    if ($hBytes.Length -ge 3 -and $hBytes[0] -eq 0xEF -and $hBytes[1] -eq 0xBB -and $hBytes[2] -eq 0xBF) {
        Fail-Result -Reason 'handoff_bom_forbidden' -Detail 'HandoffFile must be UTF-8 without BOM.'
    }
    $handoffRaw = $script:Utf8NoBom.GetString($hBytes)
} else {
    $handoffRaw = $Handoff
}

$handoffCheck = Test-CanonicalHandoff -Text $handoffRaw
if (-not $handoffCheck.Valid) {
    Fail-Result -Reason 'invalid_handoff' -Detail "Canonical POLYGLYPHxSIGMA/1 handoff validation failed: $($handoffCheck.Reason)"
}
$canonicalHandoff = $handoffCheck.Normalized

$effectiveTools = if ($ReadOnly -or $profileSpec.Kind -eq 'attacker') { 'read' } else { $profileSpec.Tools }

try {
    $piCmd = Resolve-PiCommand -ExplicitExecutable $PiExecutable -ExplicitPrefixArgs $PiPrefixArgs
} catch {
    Fail-Result -Reason 'pi_not_available' -Detail $_.Exception.Message -Extra @{
        expected_model    = $profileSpec.Model
        expected_thinking = $profileSpec.Thinking
        handoff_verified  = $true
    }
}

$promptSections = @()
if ($profileSpec.DefaultReads.Count -gt 0) {
    $promptSections += "[Read from: $($profileSpec.DefaultReads -join ', ')]"
}
$promptSections += $profileSpec.PolyglyphBody
if ($ReadOnly -and $profileSpec.Kind -eq 'worker') {
    $promptSections += 'Read-only override active: tools restricted to read; perform no edits or command execution.'
}
$assembledSystemPrompt = ($promptSections -join "`n`n") + "`n"

if ($DryRun) {
    Write-ResultJson -Payload ([ordered]@{
        schema               = 'pi-worker-dryrun/v1'
        profile              = $profileSpec.Name
        profile_path         = $profileSpec.Path
        profile_kind         = $profileSpec.Kind
        expected_model       = $profileSpec.Model
        expected_thinking    = $profileSpec.Thinking
        tools                = $effectiveTools
        working_directory    = $resolvedWorkDir
        executable           = $piCmd.FilePath
        prefix_args          = @($piCmd.PrefixArgs)
        handoff_verified     = $true
        polyglyph_profile_ok = $true
        default_reads        = @($profileSpec.DefaultReads)
    }) -ExitCode 0
}

$tmpPromptFile = Join-Path ([IO.Path]::GetTempPath()) ("pi-worker-profile-" + [guid]::NewGuid().ToString('N') + ".md")
try {
    [IO.File]::WriteAllText($tmpPromptFile, $assembledSystemPrompt, $script:Utf8NoBom)

    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $piCmd.FilePath
    $psi.WorkingDirectory = $resolvedWorkDir
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $script:Utf8NoBom
    $psi.StandardErrorEncoding = $script:Utf8NoBom

    foreach ($pArg in $piCmd.PrefixArgs) { [void]$psi.ArgumentList.Add($pArg) }
    foreach ($arg in @(
        '--mode', 'json',
        '-p',
        '--no-session',
        '--no-extensions',
        '--no-mcp',
        '--no-prompt-templates',
        '--no-themes',
        '--no-context-files',
        '--model', $profileSpec.Model,
        '--thinking', $profileSpec.Thinking,
        '--tools', $effectiveTools,
        '--append-system-prompt', $tmpPromptFile
    )) {
        [void]$psi.ArgumentList.Add($arg)
    }

    $proc = [System.Diagnostics.Process]::Start($psi)
    if ($null -eq $proc) {
        Fail-Result -Reason 'process_start_failed' -Detail 'Failed to start Pi process.' -Extra @{
            expected_model    = $profileSpec.Model
            expected_thinking = $profileSpec.Thinking
            handoff_verified  = $true
        }
    }

    $stdinWriter = New-Object System.IO.StreamWriter($proc.StandardInput.BaseStream, $script:Utf8NoBom)
    $stdinWriter.Write($canonicalHandoff)
    $stdinWriter.Flush()
    $stdinWriter.Close()

    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()

    $finished = $proc.WaitForExit($TimeoutSeconds * 1000)
    if (-not $finished) {
        try { $proc.Kill($true) } catch { try { $proc.Kill() } catch {} }
        Fail-Result -Reason 'timeout' -Detail "Pi subworker timed out after $TimeoutSeconds seconds." -Extra @{
            expected_model    = $profileSpec.Model
            expected_thinking = $profileSpec.Thinking
            tools             = $effectiveTools
            working_directory = $resolvedWorkDir
            handoff_verified  = $true
        }
    }

    $stdoutText = $stdoutTask.GetAwaiter().GetResult()
    $stderrText = $stderrTask.GetAwaiter().GetResult()
    $exitCode = $proc.ExitCode

    $parsed = Parse-PiJsonOutput -StdOut $stdoutText
    $actualFullModel = if ($parsed.Found -and $parsed.Provider -and $parsed.Model) { "$($parsed.Provider)/$($parsed.Model)" } else { '' }
    $thinkingMatches = $parsed.Found -and (-not [string]::IsNullOrEmpty($parsed.ThinkingLevel)) -and ($parsed.ThinkingLevel -ceq $profileSpec.Thinking)
    $modelVerified = $parsed.Found -and ($actualFullModel -ceq $profileSpec.Model) -and $thinkingMatches

    $stderrSummary = ''
    if (-not [string]::IsNullOrWhiteSpace($stderrText)) {
        $stderrLines = @($stderrText -split "`r?`n" | Where-Object { $_ -ne '' })
        $stderrSummary = ($stderrLines | Select-Object -First 8) -join "`n"
    }

    $failureReason = $null
    $effectiveStatus = 'FAILED'
    $resultExitCode = 1

    if ($exitCode -ne 0) {
        $failureReason = 'process_error'
    } elseif (-not $parsed.Found -or [string]::IsNullOrEmpty($actualFullModel)) {
        $failureReason = 'missing_model_proof'
    } elseif ([string]::IsNullOrEmpty($parsed.ThinkingLevel)) {
        $failureReason = 'missing_thinking_proof'
    } elseif (-not $modelVerified) {
        $failureReason = 'model_mismatch'
    } elseif ([string]::IsNullOrWhiteSpace($parsed.FinalText)) {
        $failureReason = 'empty_response'
    } elseif (-not $parsed.CommunicationValid) {
        $failureReason = 'invalid_reply_communication'
    } else {
        $effectiveStatus = $parsed.RtsStatus
        if ($effectiveStatus -eq 'SUCCESS') {
            $resultExitCode = 0
        } elseif ($effectiveStatus -eq 'ESCALATE') {
            $resultExitCode = 2
        } else {
            $failureReason = if ($effectiveStatus -eq 'UNKNOWN') { 'missing_or_malformed_rts_status' } else { "$($profileSpec.Kind)_reported_failed" }
            $resultExitCode = 1
        }
    }

    Write-ResultJson -Payload ([ordered]@{
        schema            = 'pi-worker-result/v1'
        profile           = $profileSpec.Name
        profile_kind      = $profileSpec.Kind
        expected_model    = $profileSpec.Model
        expected_thinking = $profileSpec.Thinking
        tools             = $effectiveTools
        working_directory = $resolvedWorkDir
        process_exit_code = $exitCode
        actual_provider   = if ($parsed.Found) { $parsed.Provider } else { $null }
        actual_model      = if ($parsed.Found) { $parsed.Model } else { $null }
        actual_thinking   = if ($parsed.Found -and $parsed.ThinkingLevel) { $parsed.ThinkingLevel } else { $null }
        stop_reason       = if ($parsed.Found -and $parsed.StopReason) { $parsed.StopReason } else { $null }
        response_id       = if ($parsed.Found -and $parsed.ResponseId) { $parsed.ResponseId } else { $null }
        model_verified    = $modelVerified
        handoff_verified  = $true
        rts_status        = if ($parsed.Found) { $parsed.RtsStatus } else { 'UNKNOWN' }
        effective_status  = $effectiveStatus
        failure_reason    = $failureReason
        stderr_summary    = if ($stderrSummary) { $stderrSummary } else { $null }
        final_text        = if ($parsed.Found) { $parsed.FinalText } else { '' }
    }) -ExitCode $resultExitCode
} finally {
    if (Test-Path -LiteralPath $tmpPromptFile) {
        Remove-Item -LiteralPath $tmpPromptFile -Force -ErrorAction SilentlyContinue
    }
}
