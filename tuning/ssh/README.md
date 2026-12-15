# Windows OpenSSH PQC Tuning (`tuning/ssh/`)

[English](README.md) | [日本語](README-ja.md) | [简体中文](README-cn.md) | [For LLM (POLYGLYPH)](README-forLLM.md)

> **Privacy & portability:** Paths and installed components are resolved at runtime. No personal usernames, hostnames, Tailnet domains, drive letters, IP addresses, key fingerprints, or secrets are included.

A backup-aware Windows OpenSSH setup that keeps the built-in Windows OpenSSH server and Git for Windows OpenSSH client deliberately separate. It enables hybrid post-quantum key exchange (PQC) on a dedicated server port while preserving existing SSH data and the Windows system OpenSSH installation.

## Included files

- `Install.ps1` — previewable installer for client, server, or both.
- `Uninstall.ps1` — restores saved configuration and removes the managed firewall rule.
- `ssh_config.202612.snippet` — portable client configuration reference.
- `sshd_config.202612.snippet` — server configuration reference; global directives precede any `Match` block.
- `README.md`, `README-ja.md`, `README-cn.md` — human guides; `README-forLLM.md` — compact technical reference.

## Architecture

- **Server:** Win32-OpenSSH `10.4.0.0p1-Preview`, installed from the Microsoft-signed MSI (SHA-256 `788d8643464a01eb63640a2fd746f9ed23d106b5a901a35f88dc8cd40e446ac9`). The server enables `mlkem768x25519-sha256` and listens on **TCP port 90**. This avoids competing with WSL's existing port 22 use.
- **Client:** Git for Windows OpenSSH `10.6p1`, selected for interactive SSH and Git. Its native defaults provide `mlkem768x25519-sha256` PQC KEX and `ssh-mldsa44-ed25519` host-key support.
- The client config prioritizes `chacha20-poly1305@openssh.com`, followed by `aes128-gcm@openssh.com`, then compatible fallbacks. It does **not** pin `KexAlgorithms`, `HostKeyAlgorithms`, or `PubkeyAcceptedAlgorithms`: OpenSSH 10.x native defaults evolve and already negotiate PQC/ML-DSA where supported. Pinning those lists risks suppressing newer defaults or breaking cross-version negotiation.
- The installer can bind Windows Terminal SSH profiles and PowerShell 7 / Windows PowerShell 5.1 `ssh`, `scp`, `sftp`, and key utilities to Git for Windows OpenSSH; it can also set Git `core.sshCommand` to that same client.

## Parameters

`Install.ps1` accepts:

| Parameter | Meaning |
| --- | --- |
| `-Mode All|Client|Server` | Apply both halves (default), client only, or server only. |
| `-Port 90` | Server listen/firewall port (default 90). |
| `-FirewallProfile Private` | Server firewall profile (default `Private`). |
| `-MsiVersion`, `-MsiUrl`, `-MsiSha256` | Server package version, download URL, and expected SHA-256. |
| `-GitSshPath` | Git for Windows `ssh.exe` path used for client binding. |
| `-SkipMsiInstall` | Do not install the server MSI. |
| `-SkipWindowsTerminal` | Leave Windows Terminal settings untouched. |
| `-SkipPowerShellProfile` | Leave PowerShell 7 and 5.1 profile aliases untouched. |
| `-SkipGitConfig` | Leave Git's global `core.sshCommand` untouched. |
| `-BackupDir <path>` | Backup location (default `$USERPROFILE\.ssh\tuning-backup`). |
| `-DryRun` | Report the selected mode and port without changing files or OS settings; no elevation required. |

`Uninstall.ps1` accepts `-Mode All|Client|Server`, `-Port 90`, `-BackupDir <path>`, and `-DryRun`. Server operations require an elevated PowerShell session. Both scripts support PowerShell `-WhatIf` through `SupportsShouldProcess`.

## Preview, apply, and rollback

Run these from `tuning/ssh/` in PowerShell 7. Preview is safe without elevation:

```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -Mode All -DryRun
pwsh.exe -NoProfile -File .\Install.ps1 -Mode Client -WhatIf
```

Apply client-only without elevation, or apply server/both from elevated PowerShell (the server path verifies the Microsoft Authenticode signature and MSI hash):

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode Client
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode All -Port 90 -FirewallProfile Private
```

Restore managed settings (elevated for `All` or `Server`):

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1 -Mode All -Port 90
```

Backups are initial-state snapshots, so subsequent runs do not replace the original restore point.

## Preserved by design

- `C:\Windows\System32\OpenSSH\` is not replaced or removed; the Git for Windows client binding is explicit and reversible.
- WSL's existing port 22 use is left alone; the Windows server uses port 90.
- Existing `authorized_keys` and host keys are preserved. Uninstall restores the initial server/client configuration when backups exist and does not remove these key files.
- Client configuration uses a fenced managed block; unrelated user config remains outside it.

## Validation

After installation, inspect effective settings and service state without exposing private key material:

```powershell
ssh -V
& $GitSshPath -Q kex | Select-String 'mlkem768x25519-sha256'
& $GitSshPath -Q key | Select-String 'ssh-mldsa44-ed25519'
Get-Service sshd
Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP-90' -ErrorAction SilentlyContinue
& 'C:\Program Files\OpenSSH\sshd.exe' -t -f "$env:ProgramData\ssh\sshd_config"
& 'C:\Program Files\OpenSSH\sshd.exe' -T -f "$env:ProgramData\ssh\sshd_config" | Select-String '^(port|kexalgorithms|ciphers) '
```

For an authorized reachable test endpoint, verify negotiation with `ssh -vv -p 90 <host>` and look for `mlkem768x25519-sha256`; do not publish verbose logs containing identifying data. Validate script syntax with PowerShell's parser and rerun `Install.ps1 -DryRun`. Actual connectivity depends on network policy and peer support.

## Cipher Benchmark

Measured OpenSSL throughput on an AMD Ryzen 7 7735HS (MB/s; higher is faster). Linux native OpenSSL 3.5.7 detects AES-NI; Git for Windows uses MSYS2 OpenSSL 3.5.9, whose CPUINFO detection is N/A.

| Platform / cipher | 16B | 64B | 256B | 1KB | 8KB | 16KB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Linux AES-128-GCM | 38 | 214 | 744 | 1935 | 3135 | 3717 |
| Linux ChaCha20-Poly1305 | 245 | 552 | 1257 | 2309 | 2355 | 2328 |
| Git for Windows AES-128-GCM | 34 | 91 | 132 | 159 | 165 | 169 |
| Git for Windows ChaCha20-Poly1305 | 234 | 309 | 332 | 319 | 323 | 358 |

Friendly takeaway: **Windows (especially Git for Windows) sees ChaCha20-Poly1305 run 2.0x–6.9x faster across all packet sizes because MSYS2 OpenSSL builds without AES-NI CPUINFO detection, and even on AES-NI Linux interactive 16B–1KB traffic is 1.2x–6.4x faster on ChaCha20-Poly1305; AES-128-GCM only pulls ahead 1.3x–1.6x on >=8KB native Linux bulk transfers, which is why `chacha20-poly1305@openssh.com` is prioritized 1st and `aes128-gcm@openssh.com` 2nd.**
