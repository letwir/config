#!/bin/sh
# Run explicitly as root inside the target WSL distribution, not on Windows.
# Requires a kernel with BBR/FQ support; command failures are not ignored.
set -eu

if [ "$(id -u)" -ne 0 ]; then
    printf '%s\n' 'Run this script as root inside WSL.' >&2
    exit 1
fi
command -v modprobe >/dev/null 2>&1 || {
    printf '%s\n' 'modprobe is required (install the distribution kmod package).' >&2
    exit 1
}
command -v sysctl >/dev/null 2>&1 || {
    printf '%s\n' 'sysctl is required (install the distribution procps package).' >&2
    exit 1
}

umask 022
mkdir -p /etc/modules-load.d /etc/sysctl.d
cat > /etc/modules-load.d/99-wsl-tuning.conf <<'MODULES'
tcp_bbr
sch_fq
MODULES
cat > /etc/sysctl.d/99-wsl-tuning.conf <<'SYSCTL'
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
net.ipv4.tcp_fastopen=3
vm.swappiness=10
vm.vfs_cache_pressure=50
vm.dirty_ratio=15
vm.dirty_background_ratio=5
SYSCTL

modprobe tcp_bbr
modprobe sch_fq
sysctl --system
