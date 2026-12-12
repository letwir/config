#!/usr/bin/env bash
set -euo pipefail

# POSIX counterpart to scripts/invoke-pi-worker.ps1 (for android-termux-bash / linux-native-bash).
# Invokes Pi CLI with an allowlisted agents/pi/<profile>.md POLYGLYPHxSIGMA/1 profile,
# validates the canonical [SIGMA/1] <∑>...</∑> handoff fail-closed, and verifies
# correlated terminal provider/model/thinkingLevel from Pi --mode json output.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_HARNESS_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

exec python3 - "${DEFAULT_HARNESS_ROOT}" "$@" <<'PY'
import argparse, json, os, re, shutil, subprocess, sys, tempfile
from pathlib import Path

EXPECTED_HEADER = [
    "@meta=text/POLYGLYPH×SIGMA/1",
    "@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true",
    "@authority=SIGMA/1+routed-LRF-only;PG=representation-only",
    "@decode_failure=STOP;unknown=preserve;action=blocked;ask=true",
]

ALLOWED = {
    "worker-easy":     {"kind": "worker",   "model": "openai-codex/gpt-6-luna",  "thinking": "low",    "tools": "read,bash,edit,write"},
    "worker-medium":   {"kind": "worker",   "model": "openai-codex/gpt-6-luna",  "thinking": "medium", "tools": "read,bash,edit,write"},
    "worker-hard":     {"kind": "worker",   "model": "openai-codex/gpt-6.1-sol", "thinking": "high",   "tools": "read,bash,edit,write"},
    "attacker-low":    {"kind": "attacker", "model": "openai-codex/gpt-6-luna",  "thinking": "low",    "tools": "read"},
    "attacker-medium": {"kind": "attacker", "model": "openai-codex/gpt-6.1-sol", "thinking": "high",   "tools": "read"},
}

def emit(obj, code):
    print(json.dumps(obj, ensure_ascii=False))
    raise SystemExit(code)

def fail(profile, reason, detail, **extra):
    payload = {
        "schema": "pi-worker-result/v1",
        "profile": profile,
        "effective_status": "FAILED",
        "failure_reason": reason,
        "detail": detail,
        "model_verified": False,
        "handoff_verified": False,
    }
    payload.update(extra)
    emit(payload, 1)

# Same structural contract as lint-polyglyph.py; opaque fences do not activate affect.
TRIAD = re.compile(r'^(?:nn|ma|was|rrha) +(?:yea|ki|i|paks|a) +(?:ga|ra|wa|er) +\S.*$', re.I | re.ASCII)
FENCE = re.compile(r'^( {0,3})(`{3,}|~{3,})')

def validate_communication(text):
    if '\r' in text.replace('\r\n', ''):
        return False
    count = 0
    opened = None
    for line in text.replace('\r\n', '\n').split('\n'):
        m = FENCE.match(line)
        if opened:
            if m and m.group(2)[0] == opened[0] and len(m.group(2)) >= len(opened) and not line[m.end():].strip(' \t'):
                opened = None
            continue
        if m and (m.group(2)[0] != '`' or '`' not in line[m.end():]):
            opened = m.group(2)
            continue
        if TRIAD.fullmatch(line):
            count += 1
    return count == 1 and opened is None

def validate_handoff(text):
    if not text:
        return False, "empty_handoff"
    norm = text.replace("\r\n", "\n")
    if "\r" in norm:
        return False, "bare_cr_forbidden"
    if len(norm.encode("utf-16-le")) // 2 > 20000:
        return False, "handoff_too_large"
    if not (norm.startswith("[SIGMA/1]\n<∑>\n") and norm.endswith("\n</∑>")):
        return False, "invalid_sigma_envelope"
    if "[/SIGMA/1]" in norm:
        return False, "forbidden_sigma_close_tag"
    if norm.count("<∑>") != 1 or norm.count("</∑>") != 1 or norm.count("[SIGMA/1]") != 1:
        return False, "duplicate_envelope_marker"
    body = norm.split("\n")[2:-1]
    reserved = re.compile(r"(?:\[SIGMA/1\]|SIGMA/1(?::.*)?|∑/1: POLYGLYPH|</?[∑Γ]>)")
    if any(reserved.fullmatch(line) for line in body):
        return False, "reserved_wrapper_in_body"
    if not validate_communication(norm) or len(body) < 2 or not TRIAD.fullmatch(body[1]):
        return False, "missing_or_malformed_hymnos_triad"
    fields = ("Role:", "Target:", "Acceptance:", "Scope:", "Known facts:")
    rows = [line for line in body if line.startswith(fields)]
    if len(rows) != len(fields) or not body or body[0] != rows[0]:
        return False, "missing_or_duplicate_required_fields"
    for row, field in zip(rows, fields):
        if not row.startswith(field + " ") or not row[len(field) + 1:].strip():
            return False, f"field_order_or_spacing_invalid:{field}"
    return True, norm

def assert_safe_profile(root: Path, profile: str) -> Path:
    root_real = root.resolve()
    p = root / "agents" / "pi" / f"{profile}.md"
    if not p.is_file() or p.is_symlink():
        raise ValueError(f"profile_missing_or_symlink:{p}")
    cur = p
    while True:
        if cur.is_symlink():
            raise ValueError(f"symlink_forbidden:{cur}")
        if cur.parent == cur:
            break
        cur = cur.parent
    if root_real not in p.resolve().parents:
        raise ValueError(f"path_escape:{p}")
    return p

def read_profile(root: Path, profile: str, spec: dict):
    p = assert_safe_profile(root, profile)
    raw = p.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        raise ValueError("profile_bom_forbidden")
    text = raw.decode("utf-8").replace("\r\n", "\n")
    if "\r" in text:
        raise ValueError("profile_bare_cr")
    m = re.match(r"\A---\n(.*?)\n---\n(.*)\Z", text, re.S)
    if not m:
        raise ValueError("profile_frontmatter_invalid")
    fm_text, body_text = m.group(1), m.group(2)
    fm = {}
    reads = []
    in_reads = False
    for line in fm_text.split("\n"):
        if in_reads:
            rm = re.match(r"^\s+-\s+(.+)$", line)
            if rm:
                reads.append(rm.group(1).strip())
                continue
            if not line.strip():
                continue
            in_reads = False
        if not line.strip():
            continue
        km = re.match(r"^([A-Za-z][A-Za-z0-9]*):(.*)$", line)
        if km:
            k, v = km.group(1), km.group(2).strip()
            if k in fm:
                raise ValueError(f"profile_duplicate_key:{k}")
            fm[k] = v
            in_reads = (k == "defaultReads")
    if fm.get("name") != profile:
        raise ValueError("profile_name_mismatch")
    if "astra" in fm.get("model", "").lower():
        raise ValueError("astra_route_forbidden")
    if fm.get("model") != spec["model"]:
        raise ValueError("profile_model_mismatch")
    if fm.get("thinking") != spec["thinking"]:
        raise ValueError("profile_thinking_mismatch")
    if fm.get("extensions", "").strip():
        raise ValueError("profile_extensions_must_be_empty")
    tools = ",".join(t.strip() for t in fm.get("tools", "").split(",") if t.strip())
    if tools != spec["tools"]:
        raise ValueError("profile_tools_mismatch")
    body_lines = body_text.split("\n")
    idx = 0
    while idx < len(body_lines) and not body_lines[idx].strip():
        idx += 1
    if body_lines[idx:idx + 4] != EXPECTED_HEADER:
        raise ValueError("profile_bad_polyglyph_header")
    resolved_reads = []
    for r in reads:
        mm = re.match(r"^C:/Users/[^/]+/\.harness/(.+)$", r)
        if mm:
            cand = root / mm.group(1)
            if cand.is_file():
                resolved_reads.append(cand.as_posix())
                continue
        if Path(r).is_file():
            resolved_reads.append(Path(r).as_posix())
    return {
        "path": str(p),
        "name": profile,
        "kind": spec["kind"],
        "model": spec["model"],
        "thinking": spec["thinking"],
        "tools": tools,
        "default_reads": resolved_reads,
        "body": "\n".join(body_lines[idx:]).strip(),
    }

def main():
    default_root = Path(sys.argv[1])
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", required=True)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--handoff")
    g.add_argument("--handoff-file")
    ap.add_argument("--workdir", default=os.getcwd())
    ap.add_argument("--read-only", action="store_true")
    ap.add_argument("--timeout", type=int, default=300)
    ap.add_argument("--harness-root", default=str(default_root))
    ap.add_argument("--pi-executable")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args(sys.argv[2:])

    if args.profile not in ALLOWED:
        reason = "astra_profile_forbidden_on_pi_cli" if "astra" in args.profile.lower() else "unknown_profile"
        fail(args.profile, reason, f"Disallowed Pi profile: {args.profile}")

    root = Path(args.harness_root).resolve()
    workdir = Path(args.workdir).resolve()
    if not workdir.is_dir():
        fail(args.profile, "working_directory_missing", str(workdir))

    try:
        prof = read_profile(root, args.profile, ALLOWED[args.profile])
    except Exception as exc:
        fail(args.profile, "profile_invalid", str(exc))

    if args.handoff_file:
        hp = Path(args.handoff_file)
        if not hp.is_file():
            fail(args.profile, "handoff_file_missing", str(hp))
        hb = hp.read_bytes()
        if hb.startswith(b"\xef\xbb\xbf"):
            fail(args.profile, "handoff_bom_forbidden", "UTF-8 without BOM required")
        h_raw = hb.decode("utf-8")
    else:
        h_raw = args.handoff

    ok, h_norm = validate_handoff(h_raw)
    if not ok:
        fail(args.profile, "invalid_handoff", h_norm)

    tools = "read" if (args.read_only or prof["kind"] == "attacker") else prof["tools"]

    if args.pi_executable:
        cmd_prefix = [args.pi_executable]
    else:
        launcher = Path.home() / ".pi" / "agent" / "bin" / "pi-launcher.js"
        node = shutil.which("node")
        pi_bin = shutil.which("pi")
        if node and launcher.is_file():
            cmd_prefix = [node, str(launcher)]
        elif pi_bin:
            cmd_prefix = [pi_bin]
        else:
            fail(args.profile, "pi_not_available", "pi executable not found", expected_model=prof["model"], expected_thinking=prof["thinking"], handoff_verified=True)

    if args.dry_run:
        emit({
            "schema": "pi-worker-dryrun/v1",
            "profile": prof["name"],
            "profile_path": prof["path"],
            "profile_kind": prof["kind"],
            "expected_model": prof["model"],
            "expected_thinking": prof["thinking"],
            "tools": tools,
            "working_directory": str(workdir),
            "executable": cmd_prefix[0],
            "prefix_args": cmd_prefix[1:],
            "handoff_verified": True,
            "polyglyph_profile_ok": True,
            "default_reads": prof["default_reads"],
        }, 0)

    sections = []
    if prof["default_reads"]:
        sections.append(f"[Read from: {', '.join(prof['default_reads'])}]")
    sections.append(prof["body"])
    if args.read_only and prof["kind"] == "worker":
        sections.append("Read-only override active: tools restricted to read; perform no edits or command execution.")
    sys_prompt = "\n\n".join(sections) + "\n"

    fd, tmp_path = tempfile.mkstemp(prefix="pi-worker-profile-", suffix=".md")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(sys_prompt.encode("utf-8"))
        cmd = cmd_prefix + [
            "--mode", "json", "-p",
            "--no-session", "--no-extensions", "--no-mcp",
            "--no-prompt-templates", "--no-themes", "--no-context-files",
            "--model", prof["model"],
            "--thinking", prof["thinking"],
            "--tools", tools,
            "--append-system-prompt", tmp_path,
        ]
        try:
            res = subprocess.run(cmd, input=h_norm.encode("utf-8"), stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=str(workdir), timeout=args.timeout)
        except subprocess.TimeoutExpired:
            fail(args.profile, "timeout", f"Timed out after {args.timeout}s", expected_model=prof["model"], expected_thinking=prof["thinking"], tools=tools, working_directory=str(workdir), handoff_verified=True)

        stdout = res.stdout.decode("utf-8", errors="replace")
        stderr = res.stderr.decode("utf-8", errors="replace")
        last_assistant = None
        communication_valid = True
        for line in stdout.splitlines():
            s = line.strip()
            if not s.startswith("{"):
                continue
            try:
                ev = json.loads(s)
            except Exception:
                continue
            messages = ev.get("messages", []) if ev.get("type") == "agent_end" else [ev.get("message")] if ev.get("type") == "message_end" else []
            for message in messages:
                if isinstance(message, dict) and message.get("role") == "assistant":
                    message_text = ''.join(p.get('text', '') for p in (message.get('content') or []) if isinstance(p, dict) and p.get('type') == 'text')
                    if message_text.strip() and not validate_communication(message_text):
                        communication_valid = False
            if ev.get("type") == "agent_end" and isinstance(ev.get("messages"), list):
                for m in ev["messages"]:
                    if isinstance(m, dict) and m.get("role") == "assistant":
                        last_assistant = m
            elif ev.get("type") == "message_end" and isinstance(ev.get("message"), dict) and ev["message"].get("role") == "assistant":
                last_assistant = ev["message"]

        provider = (last_assistant or {}).get("provider") or ""
        model = (last_assistant or {}).get("model") or ""
        thinking = (last_assistant or {}).get("thinkingLevel") or ""
        stop_reason = (last_assistant or {}).get("stopReason") or None
        response_id = (last_assistant or {}).get("responseId") or None
        parts = [p.get("text", "") for p in ((last_assistant or {}).get("content") or []) if isinstance(p, dict) and p.get("type") == "text"]
        final_text = "".join(parts).strip()
        first_line = final_text.splitlines()[0].strip() if final_text else ""
        rts_matches = re.findall(r"(?m)^RTS_STATUS:\s*(SUCCESS|FAILED|ESCALATE)\s*$", final_text)
        m_first = re.fullmatch(r"RTS_STATUS: (SUCCESS|FAILED|ESCALATE)", first_line)
        rts_status = m_first.group(1) if (m_first and len(rts_matches) == 1) else "UNKNOWN"

        actual_full = f"{provider}/{model}" if (provider and model) else ""
        model_verified = bool(last_assistant and actual_full == prof["model"] and bool(thinking) and thinking == prof["thinking"])
        failure_reason = None
        effective_status = "FAILED"
        code = 1

        if res.returncode != 0:
            failure_reason = "process_error"
        elif not actual_full:
            failure_reason = "missing_model_proof"
        elif not thinking:
            failure_reason = "missing_thinking_proof"
        elif not model_verified:
            failure_reason = "model_mismatch"
        elif not final_text:
            failure_reason = "empty_response"
        elif not communication_valid or not validate_communication(final_text):
            failure_reason = "invalid_reply_communication"
        else:
            effective_status = rts_status
            if effective_status == "SUCCESS":
                code = 0
            elif effective_status == "ESCALATE":
                code = 2
            else:
                failure_reason = "missing_or_malformed_rts_status" if effective_status == "UNKNOWN" else f"{prof['kind']}_reported_failed"

        stderr_lines = [l for l in stderr.splitlines() if l.strip()][:8]
        emit({
            "schema": "pi-worker-result/v1",
            "profile": prof["name"],
            "profile_kind": prof["kind"],
            "expected_model": prof["model"],
            "expected_thinking": prof["thinking"],
            "tools": tools,
            "working_directory": str(workdir),
            "process_exit_code": res.returncode,
            "actual_provider": provider or None,
            "actual_model": model or None,
            "actual_thinking": thinking or None,
            "stop_reason": stop_reason,
            "response_id": response_id,
            "model_verified": model_verified,
            "handoff_verified": True,
            "rts_status": rts_status,
            "effective_status": effective_status,
            "failure_reason": failure_reason,
            "stderr_summary": "\n".join(stderr_lines) if stderr_lines else None,
            "final_text": final_text,
        }, code)
    finally:
        if os.path.exists(tmp_path):
            os.remove(tmp_path)

if __name__ == "__main__":
    main()
PY
