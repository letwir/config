#!/usr/bin/env bash
set -euo pipefail

usage() { printf 'Usage: %s [--home DIR] [--dry-run]\n' "$0"; }
home_dir="${HOME:?HOME is not set}"
dry_run=0
while (($#)); do
  case "$1" in
    --home) (($# >= 2)) || { usage >&2; exit 2; }; home_dir=$2; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
root="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
if [[ -d "$home_dir" ]]; then
  home_dir="$(CDPATH='' cd -- "$home_dir" && pwd -P)"
else
  home_parent="$(dirname -- "$home_dir")"
  home_leaf="$(basename -- "$home_dir")"
  home_dir="$(CDPATH='' cd -- "$home_parent" && pwd -P)/$home_leaf"
fi
pi="$home_dir/.pi/agent"
gem="$home_dir/.gemini"

link_one() {
  local target=$1 link=$2
  if [[ -L "$link" ]]; then
    local actual
    actual="$(readlink -f -- "$link" 2>/dev/null || true)"
    if [[ "$actual" == "$(readlink -f -- "$target")" ]]; then printf 'OK existing link %s\n' "$link"; return; fi
    printf 'CONFLICT (preserved): %s\n' "$link" >&2; return 1
  fi
  if [[ -e "$link" ]]; then printf 'CONFLICT (preserved): %s\n' "$link" >&2; return 1; fi
  if [[ ! -e "$target" ]]; then printf 'MISSING SOURCE: %s\n' "$target" >&2; return 1; fi
  printf '%s %s -> %s\n' "$([[ $dry_run == 1 ]] && printf WOULD || printf LINK)" "$link" "$target"
  if [[ $dry_run == 1 ]]; then return; fi
  mkdir -p -- "$(dirname -- "$link")"
  export MSYS=winsymlinks:nativestrict
  ln -s -- "$target" "$link"
  if [[ ! -L "$link" ]]; then printf 'NOT A SYMBOLIC LINK (preserved): %s\n' "$link" >&2; return 1; fi
}
failed=0
for name in README-forLLM.md POLYGLYPH.md POLYGLYPH.core.md AGENTS.md HARDWARE.md rules agents skills scripts etl evaluation persona; do
  link_one "$root/$name" "$pi/$name" || failed=1
  link_one "$root/$name" "$gem/$name" || failed=1
done
link_one "$root/AGENTS.md" "$gem/GEMINI.md" || failed=1
link_one "$root/agents" "$gem/subagents" || failed=1
((failed == 0)) || exit 1
