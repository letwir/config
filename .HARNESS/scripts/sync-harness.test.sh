#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
SCRIPT=$SCRIPT_DIR/sync-harness.sh
root=$(mktemp -d "${TMPDIR:-/tmp}/sync pi tests.XXXXXX")
trap 'rm -rf -- "$root"' EXIT
ok=0
run_expect() { local want=$1; shift; local actual=0; bash "$SCRIPT" "$@" >/dev/null 2>&1 || actual=$?; [[ $actual == "$want" ]] || { echo "FAIL expected $want got $actual: $*" >&2; exit 1; }; ok=$((ok+1)); }
fixture() { mkdir -p "$root/$1/.harness/skills" "$root/$1/.pi/agent"; }
fixture 'space home'
mkdir -p "$root/space home/.pi/agent/skills/example"
printf 'fixture\n' > "$root/space home/.pi/agent/skills/example/SKILL.md"
run_expect 0 --consolidate --home "$root/space home" --pass-thru
mf=$(printf '%s\n' "$root/space home/.harness/manifests/"*.json)
python3 - "$mf" <<'PY'
import json,sys
m=json.load(open(sys.argv[1])); required=('version','run_id','status','conflict_policy','backup_path','sources','conflicts','before','after','operations')
assert all(k in m for k in required),m
assert m['version']==1 and m['status']=='Applied' and m['run_id']
assert all('/.pi/agent/skills' in source for source in m['sources'])
PY
[[ -f "$root/space home/.harness/skills/example/SKILL.md" ]]
run_expect 0 --restore-manifest "$mf" --home "$root/space home"
[[ ! -e "$root/space home/.harness/skills/example" ]]
fixture 'dry run'; mkdir -p "$root/dry run/.pi/agent/skills/x"; echo data > "$root/dry run/.pi/agent/skills/x/a"
run_expect 0 --consolidate --dry-run --home "$root/dry run"
[[ ! -e "$root/dry run/.harness/skills/x" && ! -e "$root/dry run/.harness/manifests" ]]
# Single supported consumer: test wrong link, then ordinary-directory backup separately.
fixture 'wrong link'; mkdir -p "$root/wrong link/wrong"
ln -s "$root/wrong link/wrong" "$root/wrong link/.pi/agent/skills"
run_expect 1 --check --home "$root/wrong link"
run_expect 0 --link-skills --home "$root/wrong link"
run_expect 0 --check --home "$root/wrong link"
fixture 'ordinary'; mkdir -p "$root/ordinary/.pi/agent/skills/old"
run_expect 0 --link-skills --home "$root/ordinary"
backup=$(compgen -G "$root/ordinary/.pi/agent/skills.bak-*" || true)
[[ -n $backup && -d $backup && -L "$root/ordinary/.pi/agent/skills" ]]
run_expect 0 --check --home "$root/ordinary"
fixture 'missing'; rm -rf -- "$root/missing/.harness/skills"
run_expect 1 --check --home "$root/missing"
fixture 'conflict'; echo destination > "$root/conflict/.harness/skills/a"
mkdir -p "$root/conflict/.pi/agent/skills"; echo source > "$root/conflict/.pi/agent/skills/a"
run_expect 1 --consolidate --home "$root/conflict"
[[ $(< "$root/conflict/.harness/skills/a") == destination ]]
run_expect 0 --consolidate --conflict-policy PreferSource --home "$root/conflict"
[[ $(< "$root/conflict/.harness/skills/a") == source ]]
printf 'PASS (%d command assertions plus filesystem/manifest assertions)\n' "$ok"
