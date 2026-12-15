# Windows OpenSSH PQC 调优 (`tuning/ssh/`)

[English](README.md) | [日本語](README-ja.md) | [简体中文](README-cn.md) | [LLM 参考 (POLYGLYPH)](README-forLLM.md)

> **隐私与可移植性：** 路径和安装组件均在运行时解析。文档不包含个人用户名、主机名、Tailnet 域名、盘符、IP 地址、密钥指纹或秘密信息。

这是一套支持备份与恢复的 Windows OpenSSH 配置，有意将 Windows 内置 OpenSSH 服务器与 Git for Windows OpenSSH 客户端分开。它在专用端口启用混合后量子密钥交换（PQC），同时保护现有 SSH 数据及 Windows 系统 OpenSSH。

## 文件

- `Install.ps1` — 支持预览，可选择客户端、服务器或两者。
- `Uninstall.ps1` — 恢复保存的配置并移除所管理的防火墙规则。
- `ssh_config.202612.snippet` — 可移植的客户端配置参考。
- `sshd_config.202612.snippet` — 服务器配置参考；全局指令应放在任何 `Match` 块之前。
- `README.md`、`README-ja.md`、`README-cn.md` — 人类阅读指南；`README-forLLM.md` — 精简技术参考。

## 架构

- **服务器：** Win32-OpenSSH `10.4.0.0p1-Preview`，使用 Microsoft 签名的 MSI（SHA-256 `788d8643464a01eb63640a2fd746f9ed23d106b5a901a35f88dc8cd40e446ac9`）。启用 `mlkem768x25519-sha256`，监听 **TCP 端口 90**，避免与 WSL 已占用的端口 22 冲突。
- **客户端：** Git for Windows OpenSSH `10.6p1`，用于交互式 SSH 和 Git。其原生默认值支持 PQC KEX `mlkem768x25519-sha256` 与 `ssh-mldsa44-ed25519` 主机密钥。
- 客户端优先使用 `chacha20-poly1305@openssh.com`，其次 `aes128-gcm@openssh.com`，再使用兼容性候选项。**不固定** `KexAlgorithms`、`HostKeyAlgorithms` 或 `PubkeyAcceptedAlgorithms`：OpenSSH 10.x 原生默认算法会持续演进，并可在支持时协商 PQC/ML-DSA。显式固定列表可能屏蔽新默认值或破坏跨版本协商。
- 安装器可将 Windows Terminal SSH 配置，以及 PowerShell 7 / 5.1 中的 `ssh`、`scp`、`sftp` 和密钥工具绑定到 Git for Windows OpenSSH；也可将 Git `core.sshCommand` 指向同一客户端。

## 参数

`Install.ps1` 参数：

| 参数 | 含义 |
| --- | --- |
| `-Mode All|Client|Server` | 同时应用（默认）、仅客户端或仅服务器。 |
| `-Port 90` | 服务器监听及防火墙端口（默认 90）。 |
| `-FirewallProfile Private` | 服务器防火墙配置文件（默认 `Private`）。 |
| `-MsiVersion`、`-MsiUrl`、`-MsiSha256` | 服务器软件包版本、下载 URL、预期 SHA-256。 |
| `-GitSshPath` | 用于客户端绑定的 Git for Windows `ssh.exe` 路径。 |
| `-SkipMsiInstall` | 不安装服务器 MSI。 |
| `-SkipWindowsTerminal` | 不修改 Windows Terminal 设置。 |
| `-SkipPowerShellProfile` | 不修改 PowerShell 7 / 5.1 配置文件别名。 |
| `-SkipGitConfig` | 不修改 Git 全局 `core.sshCommand`。 |
| `-BackupDir <path>` | 备份目录（默认 `$USERPROFILE\.ssh\tuning-backup`）。 |
| `-DryRun` | 仅显示模式和端口，不修改文件或系统设置；无需管理员权限。 |

`Uninstall.ps1` 支持 `-Mode All|Client|Server`、`-Port 90`、`-BackupDir <path>`、`-DryRun`。服务器操作需要管理员 PowerShell。两个脚本均通过 `SupportsShouldProcess` 支持 `-WhatIf`。

## 预览、应用与回滚

在 PowerShell 7 中从 `tuning/ssh/` 运行。预览无需提权：

```powershell
pwsh.exe -NoProfile -File .\Install.ps1 -Mode All -DryRun
pwsh.exe -NoProfile -File .\Install.ps1 -Mode Client -WhatIf
```

仅应用客户端无需管理员权限；服务器或完整模式请在管理员 PowerShell 中运行（服务器流程会验证 Microsoft Authenticode 签名及 MSI 哈希）：

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode Client
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1 -Mode All -Port 90 -FirewallProfile Private
```

恢复配置（`All` 或 `Server` 需要管理员权限）：

```powershell
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1 -Mode All -Port 90
```

备份保留首次运行前的状态，后续运行不会覆盖最初的恢复点。

## 明确保留项

- 不替换或删除 `C:\Windows\System32\OpenSSH\`；Git for Windows 客户端绑定明确且可撤销。
- 不改动 WSL 现有的端口 22；Windows 服务器使用端口 90。
- 保留现有 `authorized_keys` 和主机密钥。若备份存在，卸载会恢复初始配置，不会删除密钥文件。
- 客户端配置通过带标记的管理区块更新，区块外的用户配置保持原样。

## 验证

安装后可检查生效配置和服务状态；不要输出私钥内容：

```powershell
ssh -V
& $GitSshPath -Q kex | Select-String 'mlkem768x25519-sha256'
& $GitSshPath -Q key | Select-String 'ssh-mldsa44-ed25519'
Get-Service sshd
Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP-90' -ErrorAction SilentlyContinue
& 'C:\Program Files\OpenSSH\sshd.exe' -t -f "$env:ProgramData\ssh\sshd_config"
& 'C:\Program Files\OpenSSH\sshd.exe' -T -f "$env:ProgramData\ssh\sshd_config" | Select-String '^(port|kexalgorithms|ciphers) '
```

对获准访问的目标运行 `ssh -vv -p 90 <host>`，检查协商结果中的 `mlkem768x25519-sha256`。不要公开包含可识别信息的详细日志。用 PowerShell 解析器检查脚本语法，并再次运行 `Install.ps1 -DryRun`。实际连通性仍取决于网络策略与对端支持。

## Cipher Benchmark（密码吞吐基准）

AMD Ryzen 7 7735HS 上测得的 OpenSSL 吞吐量（MB/s，越高越快）。Linux 原生 OpenSSL 3.5.7 检测到 AES-NI；Git for Windows 的 MSYS2 OpenSSL 3.5.9 中 CPUINFO 检测为 N/A。

| 平台 / 算法 | 16B | 64B | 256B | 1KB | 8KB | 16KB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Linux AES-128-GCM | 38 | 214 | 744 | 1935 | 3135 | 3717 |
| Linux ChaCha20-Poly1305 | 245 | 552 | 1257 | 2309 | 2355 | 2328 |
| Git for Windows AES-128-GCM | 34 | 91 | 132 | 159 | 165 | 169 |
| Git for Windows ChaCha20-Poly1305 | 234 | 309 | 332 | 319 | 323 | 358 |

简单来说，**Windows（尤其是 Git for Windows）中，MSYS2 OpenSSL 构建缺少 AES-NI CPUINFO 检测，因此所有包大小下 ChaCha20-Poly1305 都快 2.0–6.9 倍。即使在支持 AES-NI 的 Linux 上，交互式 16B–1KB 流量使用 ChaCha20-Poly1305 仍快 1.2–6.4 倍；只有原生 Linux 的 >=8KB 大块传输中 AES-128-GCM 才领先 1.3–1.6 倍。** 因此优先级是 `chacha20-poly1305@openssh.com` 第一、`aes128-gcm@openssh.com` 第二。
