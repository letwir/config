#!/usr/bin/env bash
# Bash 4.4+, Git and GNU coreutils. Source ~/.harness only, never ~/.pi.
# Usage: ./backup-harness.sh [--source DIR] [--repository DIR]
#        [--backup-root DIR] [--push] [--message TEXT]
# Default sync does not stage, commit, or use the network. --push opts in.
# Local recovery trees: ../.harness-backups/<unique-id>/previous.
# Keep these backups private; a failed push retains the local commit for retry.
set -euo pipefail
source_root="${HOME}/.harness"
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
backup_base=''
push=false
message='Mirror canonical harness configuration'
fail() { printf 'Backup failed: %s\n' "$1" >&2; exit 1; }
while (($#)); do
    case "$1" in
        --source|--repository|--backup-root|--message)
            (($# >= 2)) || fail 'Missing option value.'
            case "$1" in
                --source) source_root=$2 ;;
                --repository) repo=$2 ;;
                --backup-root) backup_base=$2 ;;
                --message) message=$2 ;;
            esac
            shift 2 ;;
        --push) push=true; shift ;;
        -h|--help) printf '%s\n' 'Usage: backup-harness.sh [--source DIR] [--repository DIR] [--backup-root DIR] [--push] [--message TEXT]'; exit 0 ;;
        *) fail 'Unknown option.' ;;
    esac
done
for binary in git realpath timeout stat mktemp; do
    command -v "$binary" >/dev/null || fail "Required command missing: $binary"
done
# Ignore inherited worktree/index redirection; ordinary Git identity/transport
# configuration is retained for the explicitly requested commit/push.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
ngit() {
    local code=0
    timeout 120 git "$@" 2>/dev/null || code=$?
    ((code == 0)) || fail "Git operation failed (exit $code; diagnostics withheld)."
}
within() { [[ "$1" == "$2" || "$1" == "${2%/}/"* ]]; }
no_link() {
    local cursor=$1
    while [[ "$cursor" != / && -n "$cursor" ]]; do
        [[ ! -L "$cursor" ]] || fail 'Linked root/ancestor is not permitted.'
        cursor=$(dirname -- "$cursor")
    done
}
# Git Bash mount aliases (/tmp versus A:/TMP) need a single spelling.
# Keep symlinks unresolved so no_link can reject them explicitly.
full_path() {
    if command -v cygpath >/dev/null; then
        local normalized
        normalized=$(cygpath -au -- "$(cygpath -am -- "$1")")
        printf '%s\n' "${normalized,,}"
    else
        realpath -ms -- "$1"
    fi
}
repo=$(full_path "$repo")
source_root=$(full_path "$source_root")
no_link "$repo"
no_link "$source_root"
[[ -d "$source_root" && -f "$source_root/.gitignore" ]] || fail 'Source directory and .gitignore are required.'
actual_repo=$(ngit -C "$repo" rev-parse --show-toplevel)
# Git for Windows emits C:/... while Bash/coreutils use /c/... .
actual_repo=$(full_path "$actual_repo")
[[ "$actual_repo" == "$repo" ]] || fail 'Repository must be its Git top-level directory.'
if within "$source_root" "$repo" || within "$repo" "$source_root"; then fail 'Source and repository must not overlap.'; fi
destination="$repo/.HARNESS"
no_link "$destination"
[[ ! -e "$destination" || -d "$destination" ]] || fail 'Mirror is not a directory.'
[[ -n "$backup_base" ]] || backup_base="$(dirname -- "$repo")/.harness-backups"
backup_base=$(full_path "$backup_base")
no_link "$backup_base"
if within "$backup_base" "$repo" || within "$repo" "$backup_base" || within "$backup_base" "$source_root" || within "$source_root" "$backup_base"; then
    fail 'Backup root must be disjoint from source and repository.'
fi
if $push; then
    ngit -C "$repo" diff --cached --quiet
    [[ -n "$(ngit -C "$repo" branch --show-current)" ]] || fail 'Push requires an attached branch.'
    ngit -C "$repo" rev-parse --verify '@{upstream}' >/dev/null
fi
stage=''
metadata=''
locked=false
committed=false
cleanup() {
    local code=$?
    trap - EXIT
    [[ -z "$stage" ]] || rm -rf -- "$stage"
    [[ -z "$metadata" ]] || rm -rf -- "$metadata"
    if $locked; then rmdir -- "$repo/.harness-backup.lock" || code=1; fi
    if ((code != 0)) && $committed; then
        printf '%s\n' 'Local commit retained. Resolve the remote failure and retry git push.' >&2
    fi
    exit "$code"
}
trap cleanup EXIT
mkdir -- "$repo/.harness-backup.lock" 2>/dev/null || fail 'Another backup is running (or a stale lock needs inspection).'
locked=true
mkdir -p -- "$backup_base"
[[ "$(stat -c %d -- "$backup_base")" == "$(stat -c %d -- "$repo")" ]] || fail 'Backup must be on the repository filesystem for safe rename.'
backup=$(full_path "$(mktemp -d "$backup_base/mirror-XXXXXXXX")")
# Keep staging outside repository watchers/indexers.
stage=$(full_path "$(mktemp -d "$backup/staging-XXXXXXXX")")
metadata=$(mktemp -d "${TMPDIR:-/tmp}/harness-ignore-XXXXXXXX")
ngit init --quiet --bare --template= "$metadata"
# Empty Git metadata + overridden global excludes: source .gitignore rules only.
ngit -c core.excludesFile=/dev/null --git-dir="$metadata" --work-tree="$source_root" ls-files --others --exclude-standard -z > "$metadata/manifest"
count=0
while IFS= read -r -d '' relative; do
    case "/$relative/" in */.git/*|*/.pi/*) continue ;; esac
    case "$relative" in /*|../*|*/../*|*/..) fail 'Invalid relative source path.' ;; esac
    input_file="$source_root/$relative"
    cursor=$input_file
    linked=false
    while [[ "$cursor" != "$source_root" ]]; do
        if [[ -L "$cursor" ]]; then linked=true; break; fi
        cursor=${cursor%/*}
    done
    $linked && continue
    [[ -f "$input_file" ]] || fail 'Source changed during enumeration.'
    output_file="$stage/$relative"
    # Git supplies relative paths; the guard above rejects parent traversal.
    # Avoid spawning path converters per file (very slow under Git Bash).
    within "$output_file" "$stage" || fail 'Output path escaped staging.'
    mkdir -p -- "${output_file%/*}"
    cp -p -- "$input_file" "$output_file"
    count=$((count + 1))
done < "$metadata/manifest"
((count > 0)) && [[ -f "$stage/.gitignore" ]] || fail 'Filtered tree is empty or excludes its own ignore policy.'
previous=false
if [[ -d "$destination" ]]; then
    mv -T -- "$destination" "$backup/previous"
    previous=true
fi
if ! mv -T -- "$stage" "$destination"; then
    if $previous; then
        mv -T -- "$backup/previous" "$destination" || fail "Installation and rollback failed; inspect recovery directory: $backup"
    fi
    fail 'Installing mirror failed; previous mirror restored.'
fi
stage=''
printf 'Mirrored %s files. Recovery directory: %s\n' "$count" "$backup"
if $push; then
    ngit -C "$repo" diff --cached --quiet
    scope=(.HARNESS backup-harness.ps1 backup-harness.sh tests/test-backup-harness.ps1 tests/test-backup-harness.sh)
    existing=()
    for path in "${scope[@]}"; do [[ ! -e "$repo/$path" ]] || existing+=("$path"); done
    ngit -C "$repo" add -A -- "${existing[@]}"
    ngit -C "$repo" diff --cached --name-only -z > "$metadata/changed"
    changed=false
    while IFS= read -r -d '' path; do
        case "$path" in
            .HARNESS/*|backup-harness.ps1|backup-harness.sh|tests/test-backup-harness.ps1|tests/test-backup-harness.sh) ;;
            *) fail 'Unexpected staged path; index retained for inspection.' ;;
        esac
        changed=true
    done < "$metadata/changed"
    if $changed; then
        ngit -C "$repo" commit -m "$message" >/dev/null
        committed=true
    fi
    # A no-diff retry must still push a previously retained local commit.
    ngit -C "$repo" push
    printf '%s\n' 'Scoped backup committed (if changed) and pushed.'
fi
