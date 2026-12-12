$ErrorActionPreference = 'Stop'

$scriptPath = Join-Path $PSScriptRoot 'invoke-pi-worker.ps1'
$harnessRoot = Split-Path -Parent $PSScriptRoot
$sigma = [char]0x2211

function New-ValidHandoff {
    param([string]$Role = 'worker; difficulty=easy; 🛠=bounded CODE')
    return "[SIGMA/1]`n<$sigma>`nRole: $Role`nwas ki er bounded smoke check`nTarget: smoke check target`nAcceptance: RTS_STATUS: SUCCESS`nScope: read-only smoke check; no edits`nKnown facts: N_A`n</$sigma>"
}

function Invoke-Launcher {
    param([string[]]$Arguments)
    $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue)
    $exe = if ($pwsh) { $pwsh.Source } else { (Get-Command powershell -ErrorAction Stop).Source }
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $exe
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardOutputEncoding = $utf8
    $psi.StandardErrorEncoding = $utf8
    foreach ($a in @('-NoProfile', '-File', $scriptPath)) { [void]$psi.ArgumentList.Add($a) }
    foreach ($a in $Arguments) { [void]$psi.ArgumentList.Add($a) }
    $p = [System.Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    return [pscustomobject]@{
        ExitCode = $p.ExitCode
        StdOut   = $out.Trim()
        StdErr   = $err.Trim()
        Json     = if ($out.Trim().StartsWith('{')) { $out.Trim() | ConvertFrom-Json } else { $null }
    }
}

Describe 'invoke-pi-worker.ps1' {
    It 'rejects Astra profiles fail-closed without invoking Pi' {
        $handoff = New-ValidHandoff
        $res = Invoke-Launcher -Arguments @('-Profile', 'worker-astra', '-Handoff', $handoff, '-DryRun')
        $res.ExitCode | Should Be 1
        $res.Json.effective_status | Should Be 'FAILED'
        $res.Json.failure_reason | Should Be 'astra_profile_forbidden_on_pi_cli'
    }

    It 'rejects malformed or legacy handoffs fail-closed before launching Pi' {
        $legacy = "<$([char]0x0393)>`nSIGMA/1: PIDGEN/text`nRole: worker`nTarget: x`nAcceptance: y`nScope: z`nKnown facts: N_A`nSIGMA/1`n</$([char]0x0393)>"
        $res = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-Handoff', $legacy, '-DryRun')
        $res.ExitCode | Should Be 1
        $res.Json.failure_reason | Should Be 'invalid_handoff'

        $reordered = "[SIGMA/1]`n<$sigma>`nTarget: x`nRole: worker`nAcceptance: y`nScope: z`nKnown facts: N_A`n</$sigma>"
        $res2 = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-Handoff', $reordered, '-DryRun')
        $res2.ExitCode | Should Be 1
        $res2.Json.failure_reason | Should Be 'invalid_handoff'
    }

    It 'resolves all five allowed Pi profiles in DryRun mode with exact models and POLYGLYPH headers' {
        $cases = @(
            @{ Name = 'worker-easy';     Model = 'openai-codex/gpt-6-luna';  Thinking = 'low';    Tools = 'read,bash,edit,write' },
            @{ Name = 'worker-medium';   Model = 'openai-codex/gpt-6-luna';  Thinking = 'medium'; Tools = 'read,bash,edit,write' },
            @{ Name = 'worker-hard';     Model = 'openai-codex/gpt-6.1-sol'; Thinking = 'high';   Tools = 'read,bash,edit,write' },
            @{ Name = 'attacker-low';    Model = 'openai-codex/gpt-6-luna';  Thinking = 'low';    Tools = 'read' },
            @{ Name = 'attacker-medium'; Model = 'openai-codex/gpt-6.1-sol'; Thinking = 'high';   Tools = 'read' }
        )
        $handoff = New-ValidHandoff
        foreach ($c in $cases) {
            $res = Invoke-Launcher -Arguments @('-Profile', $c.Name, '-Handoff', $handoff, '-DryRun')
            $res.ExitCode | Should Be 0
            $res.Json.schema | Should Be 'pi-worker-dryrun/v1'
            $res.Json.expected_model | Should Be $c.Model
            $res.Json.expected_thinking | Should Be $c.Thinking
            $res.Json.tools | Should Be $c.Tools
            $res.Json.handoff_verified | Should Be $true
            $res.Json.polyglyph_profile_ok | Should Be $true
        }
    }

    It 'requires exactly one standalone valid HYMNOS line before dispatch' {
        $valid = New-ValidHandoff
        $triad = 'was ki er bounded smoke check'
        $invalid = @(
            $valid.Replace("$triad`n", ''),
            $valid.Replace($triad, "$triad`n$triad"),
            $valid.Replace($triad, 'I1: was I2: ki I3: er bounded smoke check'),
            $valid.Replace($triad, 'was ki bounded smoke check'),
            $valid.Replace($triad, 'was ki unknown bounded smoke check'),
            $valid.Replace($triad, "``````text`n$triad`n``````")
        )
        foreach ($handoff in $invalid) {
            $res = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-Handoff', $handoff, '-DryRun')
            $res.ExitCode | Should Be 1
            $res.Json.failure_reason | Should Be 'invalid_handoff'
        }
    }

    It 'restricts worker tools to read when -ReadOnly is specified' {
        $res = Invoke-Launcher -Arguments @('-Profile', 'worker-hard', '-Handoff', (New-ValidHandoff), '-ReadOnly', '-DryRun')
        $res.ExitCode | Should Be 0
        $res.Json.tools | Should Be 'read'
    }

    It 'passes POLYGLYPH profile via --append-system-prompt and exact SIGMA/1 handoff via stdin, verifying matching runtime provider/model' {
        $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('pi-worker-test-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tmpDir | Out-Null
        try {
            $mockJs = Join-Path $tmpDir 'mock-pi.js'
            $captureJson = Join-Path $tmpDir 'capture.json'
            $utf8 = New-Object System.Text.UTF8Encoding($false)
            [IO.File]::WriteAllText($mockJs, @'
const fs = require("node:fs");
const args = process.argv.slice(2);
const idx = args.indexOf("--append-system-prompt");
const promptPath = idx >= 0 ? args[idx + 1] : null;
const sysPrompt = promptPath && fs.existsSync(promptPath) ? fs.readFileSync(promptPath, "utf8") : "";
let stdin = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", c => stdin += c);
process.stdin.on("end", () => {
  const capPath = process.env.MOCK_CAPTURE_PATH;
  if (capPath) fs.writeFileSync(capPath, JSON.stringify({ args, sysPrompt, stdin }), "utf8");
  const mode = process.env.MOCK_MODE || "ok";
  if (mode === "ok") {
    console.log(JSON.stringify({ type: "agent_end", messages: [{ role: "assistant", provider: "openai-codex", model: "gpt-6-luna", thinkingLevel: "low", stopReason: "stop", responseId: "resp_mock_1", content: [{ type: "text", text: "RTS_STATUS: SUCCESS\nwas ki er mock verification\nVerified mock run." }] }] }));
  } else if (mode === "mismatch") {
    console.log(JSON.stringify({ type: "agent_end", messages: [{ role: "assistant", provider: "openai", model: "gpt-6-luna", thinkingLevel: "low", stopReason: "stop", content: [{ type: "text", text: "RTS_STATUS: SUCCESS" }] }] }));
  } else if (mode === "nomodel") {
    console.log(JSON.stringify({ type: "agent_end", messages: [{ role: "assistant", content: [{ type: "text", text: "RTS_STATUS: SUCCESS" }] }] }));
  } else if (mode === "nothinking") {
    console.log(JSON.stringify({ type: "agent_end", messages: [{ role: "assistant", provider: "openai-codex", model: "gpt-6-luna", stopReason: "stop", content: [{ type: "text", text: "RTS_STATUS: SUCCESS" }] }] }));
  } else if (mode === "badstatus") {
    console.log(JSON.stringify({ type: "agent_end", messages: [{ role: "assistant", provider: "openai-codex", model: "gpt-6-luna", thinkingLevel: "low", stopReason: "stop", content: [{ type: "text", text: "No RTS marker here.\nwas ki er mock verification" }] }] }));
  } else if (mode === "badreply" || mode === "duplicatetriad" || mode === "badintermediate") {
    const message = text => ({ role: "assistant", provider: "openai-codex", model: "gpt-6-luna", thinkingLevel: "low", stopReason: "stop", content: [{ type: "text", text }] });
    const valid = "RTS_STATUS: SUCCESS\nwas ki er mock verification";
    const text = mode === "badreply" ? "RTS_STATUS: SUCCESS\nNo triad." : mode === "duplicatetriad" ? valid + "\nma a er duplicate" : valid;
    if (mode === "badintermediate") console.log(JSON.stringify({ type: "message_end", message: message("Uncompressed intermediate") }));
    console.log(JSON.stringify({ type: "agent_end", messages: [message(text)] }));
  } else if (mode === "failed") {
    console.log(JSON.stringify({ type: "agent_end", messages: [{ role: "assistant", provider: "openai-codex", model: "gpt-6-luna", thinkingLevel: "low", stopReason: "stop", content: [{ type: "text", text: "RTS_STATUS: FAILED\nwas ki er mock verification\nBlocked." }] }] }));
  }
});
'@, $utf8)
            $handoffFile = Join-Path $tmpDir 'handoff.txt'
            $handoff = New-ValidHandoff
            [IO.File]::WriteAllText($handoffFile, $handoff, $utf8)
            $nodeExe = (Get-Command node -ErrorAction Stop).Source

            $env:MOCK_CAPTURE_PATH = $captureJson
            $env:MOCK_MODE = 'ok'
            $res = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
            $res.ExitCode | Should Be 0
            $res.Json.model_verified | Should Be $true
            $res.Json.effective_status | Should Be 'SUCCESS'
            $res.Json.actual_provider | Should Be 'openai-codex'
            $res.Json.actual_model | Should Be 'gpt-6-luna'
            $res.Json.actual_thinking | Should Be 'low'

            $cap = Get-Content -Raw -LiteralPath $captureJson | ConvertFrom-Json
            $cap.stdin | Should Be $handoff
            ($cap.sysPrompt -like '*@meta=text/POLYGLYPH×SIGMA/1*') | Should Be $true
            ($cap.sysPrompt -like '*Pi adapter→shared ../worker.md contract*') | Should Be $true
            ($cap.args -contains '--no-extensions') | Should Be $true
            ($cap.args -contains '--no-mcp') | Should Be $true

            $env:MOCK_MODE = 'mismatch'
            $resMismatch = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
            $resMismatch.ExitCode | Should Be 1
            $resMismatch.Json.model_verified | Should Be $false
            $resMismatch.Json.failure_reason | Should Be 'model_mismatch'

            $env:MOCK_MODE = 'nomodel'
            $resNoModel = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
            $resNoModel.ExitCode | Should Be 1
            $resNoModel.Json.failure_reason | Should Be 'missing_model_proof'

            $env:MOCK_MODE = 'nothinking'
            $resNoThinking = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
            $resNoThinking.ExitCode | Should Be 1
            $resNoThinking.Json.failure_reason | Should Be 'missing_thinking_proof'

            $env:MOCK_MODE = 'badstatus'
            $resBadAttacker = Invoke-Launcher -Arguments @('-Profile', 'attacker-low', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
            $resBadAttacker.ExitCode | Should Be 1
            $resBadAttacker.Json.effective_status | Should Be 'UNKNOWN'
            $resBadAttacker.Json.failure_reason | Should Be 'missing_or_malformed_rts_status'

            foreach ($mode in @('badreply', 'duplicatetriad', 'badintermediate')) {
                $env:MOCK_MODE = $mode
                $resInvalid = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
                $resInvalid.ExitCode | Should Be 1
                $resInvalid.Json.failure_reason | Should Be 'invalid_reply_communication'
            }

            $env:MOCK_MODE = 'failed'
            $resFailed = Invoke-Launcher -Arguments @('-Profile', 'worker-easy', '-HandoffFile', $handoffFile, '-PiExecutable', $nodeExe, '-PiPrefixArgs', $mockJs, '-WorkingDirectory', $harnessRoot)
            $resFailed.ExitCode | Should Be 1
            $resFailed.Json.effective_status | Should Be 'FAILED'
            $resFailed.Json.failure_reason | Should Be 'worker_reported_failed'
        } finally {
            Remove-Item Env:MOCK_CAPTURE_PATH -ErrorAction SilentlyContinue
            Remove-Item Env:MOCK_MODE -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
