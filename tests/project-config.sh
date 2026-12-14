#!/usr/bin/env bash
# Tests plugins/sdd-kit/scripts/project-config.sh: which project config the kit loads.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
s="$here/plugins/sdd-kit/scripts/project-config.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_PROJECT_CONFIG
fail(){ echo "FAIL: project-config $1" >&2; exit 1; }
expect(){ [ "$2" = "$3" ] || fail "$1: expected '$3', got '$2'"; }

repo="$tmp/Repo"; git init -q "$repo"
expect "no remote" "$(bash "$s" "$repo")" "derived $tmp/cfg/sdd-kit/projects/local/repo.yml"

for u in git@github.com:Owner/My-Repo.git https://github.com/Owner/My-Repo https://github.com/Owner/My-Repo.git ssh://git@github.com/Owner/My-Repo.git; do
  git -C "$repo" remote remove origin 2>/dev/null || true; git -C "$repo" remote add origin "$u"
  expect "remote $u" "$(bash "$s" "$repo")" "derived $tmp/cfg/sdd-kit/projects/owner/my-repo.yml"
done

mkdir -p "$tmp/cfg/sdd-kit/projects/owner"; echo "version: 1" > "$tmp/cfg/sdd-kit/projects/owner/my-repo.yml"
expect "user-side file" "$(bash "$s" "$repo")" "file $tmp/cfg/sdd-kit/projects/owner/my-repo.yml"

echo "version: 1" > "$repo/.sdd-kit.yml"
expect "repo file wins over user-side" "$(bash "$s" "$repo")" "file $repo/.sdd-kit.yml"

echo "version: 1" > "$tmp/explicit.yml"
expect "env wins" "$(SDD_KIT_PROJECT_CONFIG="$tmp/explicit.yml" bash "$s" "$repo")" "file $tmp/explicit.yml"
SDD_KIT_PROJECT_CONFIG="$tmp/missing.yml" bash "$s" "$repo" >/dev/null 2>&1 && fail "env pointing to a missing file: expected exit 1"

mkdir -p "$repo/sub"; expect "subdirectory" "$(bash "$s" "$repo/sub")" "file $repo/.sdd-kit.yml"
set +e; bash "$s" "$tmp" >/dev/null 2>&1; rc=$?; set -e
expect "not a git tree exit" "$rc" "2"

echo "PASS: project-config"
