@meta=text/POLYGLYPH×SIGMA/1
@codec=nearest_ancestor(POLYGLYPH.md);read_before_body=true
@authority=SIGMA/1+routed-LRF-only;PG=representation-only
@decode_failure=STOP;unknown=preserve;action=blocked;ask=true

# tuning/ssh/ — Windows OpenSSH PQC bundle

📚=README.md(en),README-ja.md(ja),README-cn.md(zh-cn); 本書=technical_reference≠authority≠execution_grant.
🎯=separate(Win32-OpenSSH_server,Git_for_Windows_OpenSSH_client); backup-aware install/restore; privacy=portable; no personal identifiers/secrets.

## Components & parameters
- `Install.ps1`: `-Mode All|Client|Server`(default All), `-Port 90`, `-FirewallProfile Private`, `-MsiVersion`, `-MsiUrl`, `-MsiSha256`, `-GitSshPath`, `-SkipMsiInstall`, `-SkipWindowsTerminal`, `-SkipPowerShellProfile`, `-SkipGitConfig`, `-BackupDir`, `-DryRun`; supports `-WhatIf`.
- `Uninstall.ps1`: `-Mode All|Client|Server`, `-Port 90`, `-BackupDir`, `-DryRun`; supports `-WhatIf`. Server/All live operations require elevated PowerShell.
- `ssh_config.202612.snippet`, `sshd_config.202612.snippet`: reference snippets; server global directives precede `Match`.
- Server=Win32-OpenSSH `10.4.0.0p1-Preview`; Microsoft MSI SHA-256 `788d8643464a01eb63640a2fd746f9ed23d106b5a901a35f88dc8cd40e446ac9`; KEX includes `mlkem768x25519-sha256`; listen TCP `90` to avoid WSL port `22` conflict.
- Client=Git for Windows OpenSSH `10.6p1`; native defaults include `mlkem768x25519-sha256` PQC KEX and `ssh-mldsa44-ed25519` host-key algorithm. Bind Windows Terminal, PowerShell 7/5.1 commands, and Git `core.sshCommand` to Git OpenSSH.
- Client cipher order: `chacha20-poly1305@openssh.com`, `aes128-gcm@openssh.com`, then fallbacks. Leave `KexAlgorithms`, `HostKeyAlgorithms`, `PubkeyAcceptedAlgorithms` unset: OpenSSH 10.x native defaults preserve cross-version PQC/ML-DSA negotiation; explicit lists can suppress evolving defaults.

## Preview / apply / rollback
```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -Mode All -DryRun
pwsh.exe -NoProfile -File .\Install.ps1 -Mode Client -WhatIf
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode Client
# Elevated PowerShell for Server/All:
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode All -Port 90 -FirewallProfile Private
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1 -Mode All -Port 90
```

## Invariants & checks
- MUST preserve `C:\Windows\System32\OpenSSH\`, WSL port 22, existing `authorized_keys` and host keys; backups preserve initial settings; managed client block does not replace unrelated config.
- Verify: `ssh -V`; Git client `-Q kex` / `-Q key` for named PQC algorithms; `Get-Service sshd`; firewall rule; `sshd.exe -t -f "$env:ProgramData\ssh\sshd_config"`; inspect `sshd.exe -T`; parser-check scripts; rerun `Install.ps1 -DryRun`. Authorized endpoint test: `ssh -vv -p 90 <host>`; protect identifying logs. No live mutation is implied by this reference.

## Cipher benchmark summary
AMD Ryzen 7 7735HS; OpenSSL speed MB/s; sizes 16B/64B/256B/1KB/8KB/16KB. Linux native OpenSSL 3.5.7 (AES-NI): AES-128-GCM `38/214/744/1935/3135/3717`; ChaCha20-Poly1305 `245/552/1257/2309/2355/2328`. Git for Windows MSYS2 OpenSSL 3.5.9 (CPUINFO=N/A): AES-128-GCM `34/91/132/159/165/169`; ChaCha20-Poly1305 `234/309/332/319/323/358`. Windows/Git ChaCha is 2.0x–6.9x faster at every size; Linux interactive 16B–1KB favors ChaCha 1.2x–6.4x, while native Linux >=8KB bulk favors AES-GCM 1.3x–1.6x. Hence ChaCha first, AES-128-GCM second.
