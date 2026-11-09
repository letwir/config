#!/usr/bin/env bash
set -euo pipefail
script=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)/backup-harness.sh
root=$(mktemp -d "${TMPDIR:-/tmp}/harness-shell-test-XXXXXXXX")
trap 'rm -rf -- "$root"' EXIT
source_root="$root/source with spaces"
repo="$root/repo with spaces"
backup="$root/backups"
mkdir -p -- "$source_root/ignored" "$source_root/nested" "$repo/.HARNESS" "$source_root/.git" "$source_root/.pi"
git init --quiet "$repo"
git -C "$repo" config user.email fixture@example.invalid
git -C "$repo" config user.name Fixture
printf keep > "$repo/unrelated.txt"
git -C "$repo" add unrelated.txt
git -C "$repo" commit --quiet -m fixture
printf '.env*\n*.tmp\nignored/*\n!ignored/keep.txt\n' > "$source_root/.gitignore"
printf synthetic > "$source_root/.env"
printf excluded > "$source_root/drop.tmp"
printf included > "$source_root/ignored/keep.txt"
printf excluded > "$source_root/ignored/drop.txt"
printf '*.log\n' > "$source_root/nested/.gitignore"
printf excluded > "$source_root/nested/drop.log"
printf unicode > "$source_root/nested/日本語 file.txt"
printf legitimate > "$source_root/token-auth-doc.md"
printf metadata > "$source_root/.git/config"
printf excluded > "$source_root/.pi/sentinel"
printf old > "$repo/.HARNESS/stale.txt"
printf 'token-auth-doc.md\n' > "$root/global-ignore"
export GIT_CONFIG_GLOBAL="$root/fixture.gitconfig"
git config --file "$GIT_CONFIG_GLOBAL" core.excludesFile "$root/global-ignore"
mkdir -p -- "$root/template/info"
printf 'token-auth-doc.md\n' > "$root/template/info/exclude"
git config --file "$GIT_CONFIG_GLOBAL" init.templateDir "$root/template"
# Directory and file links must not be followed (Git Bash may lack privileges).
linked=false
if MSYS=winsymlinks:nativestrict ln -s "$source_root/ignored" "$source_root/linked" 2>/dev/null; then
    if [[ -L "$source_root/linked" ]]; then linked=true; else rm -rf -- "$source_root/linked"; fi
fi
bash "$script" --source "$source_root" --repository "$repo" --backup-root "$backup"
for path in .env drop.tmp ignored/drop.txt nested/drop.log .git .pi stale.txt; do
    [[ ! -e "$repo/.HARNESS/$path" ]] || { printf 'Unexpected: %s\n' "$path" >&2; exit 1; }
done
if $linked; then [[ ! -e "$repo/.HARNESS/linked" ]]; fi
for path in .gitignore ignored/keep.txt token-auth-doc.md 'nested/日本語 file.txt'; do
    [[ -f "$repo/.HARNESS/$path" ]] || { printf 'Missing: %s\n' "$path" >&2; exit 1; }
done
previous=("$backup"/*/previous/stale.txt)
[[ -f "${previous[0]}" ]]
git -C "$repo" diff --cached --quiet
bash "$script" --source "$source_root" --repository "$repo" --backup-root "$backup"
printf staged > "$repo/unrelated.txt"
git -C "$repo" add unrelated.txt
if bash "$script" --source "$source_root" --repository "$repo" --backup-root "$backup" --push 2>/dev/null; then exit 1; fi
[[ "$(git -C "$repo" diff --cached --name-only)" == unrelated.txt ]]
if bash "$script" --source "$repo" --repository "$repo" --backup-root "$backup" 2>/dev/null; then exit 1; fi
if bash "$script" --source "$source_root" --repository "$repo" --backup-root "$repo/unsafe-backup" 2>/dev/null; then exit 1; fi
git -C "$repo" reset --quiet
remote="$root/remote.git"
git init --bare --quiet "$remote"
git -C "$repo" remote add origin "$remote"
git -C "$repo" push --quiet -u origin HEAD
bash "$script" --source "$source_root" --repository "$repo" --backup-root "$backup" --push
[[ "$(git -C "$repo" rev-parse HEAD)" == "$(git --git-dir="$remote" rev-parse HEAD)" ]]
printf new > "$source_root/new.txt"
old_head=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" remote set-url origin "$root/missing.git"
if bash "$script" --source "$source_root" --repository "$repo" --backup-root "$backup" --push 2>/dev/null; then exit 1; fi
[[ "$(git -C "$repo" rev-parse HEAD)" != "$old_head" ]]
git -C "$repo" diff --cached --quiet
printf '%s\n' 'PASS: Bash sync, ignores, Unicode, metadata/pi exclusion, backup/prune, rerun, guards, local push and failed-push recovery.'
