#!/usr/bin/env bash
# Tests plugins/sdd-kit/scripts/project-config.sh: which project config the kit loads.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
s="$here/plugins/sdd-kit/scripts/project-config.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_PROJECT_CONFIG
p="$tmp/cfg/sdd-kit/projects"
fail(){ echo "FAIL: project-config $1" >&2; exit 1; }
expect(){ [ "$2" = "$3" ] || fail "$1: expected '$3', got '$2'"; }
origin(){ git -C "$repo" remote remove origin 2>/dev/null || true; git -C "$repo" remote add origin "$1"; }

repo="$tmp/Repo"; git init -q "$repo"
expect "no remote" "$(bash "$s" "$repo")" "derived $p/local/repo.yml"
set +e; key=$(bash "$s" --repo-key "$repo" 2>/dev/null); rc=$?; set -e
expect "no remote: no key" "$key:$rc" ":3"

for u in git@github.com:Owner/My-Repo.git https://github.com/Owner/My-Repo https://github.com/Owner/My-Repo.git \
  https://github.com/Owner/My-Repo/ https://github.com/Owner/My-Repo.git/ ssh://git@github.com/Owner/My-Repo.git \
  ssh://git@github.com:22/Owner/My-Repo.git https://GitHub.com/Owner/My-Repo; do
  origin "$u"
  expect "remote $u" "$(bash "$s" "$repo")" "derived $p/github.com/owner/my-repo.yml"
  expect "key $u" "$(bash "$s" --repo-key "$repo")" "github.com/owner/my-repo"
done

origin https://gitlab.com/Owner/My-Repo
expect "other host does not collide" "$(bash "$s" "$repo")" "derived $p/gitlab.com/owner/my-repo.yml"
origin https://gitlab.com/Group/Sub/My-Repo.git/
expect "subgroup keeps the full path" "$(bash "$s" "$repo")" "derived $p/gitlab.com/group/sub/my-repo.yml"
origin "$tmp/remotes/My-Repo.git"
expect "local path remote" "$(bash "$s" "$repo")" "derived $p/local/my-repo.yml"
set +e; key=$(bash "$s" --repo-key "$repo" 2>/dev/null); rc=$?; set -e
expect "local path remote: no key" "$key:$rc" ":3"

origin git@github.com:Owner/My-Repo.git
mkdir -p "$p/owner"; echo "version: 1" > "$p/owner/my-repo.yml"
out=$(bash "$s" "$repo" 2>"$tmp/err")
expect "0.3.x path still loads" "$out" "file $p/owner/my-repo.yml"
grep -q "move it to $p/github.com/owner/my-repo.yml" "$tmp/err" || fail "0.3.x path: no migration notice"

mkdir -p "$p/github.com/owner"; echo "version: 1" > "$p/github.com/owner/my-repo.yml"
out=$(bash "$s" "$repo" 2>"$tmp/err")
expect "user-side file wins over the 0.3.x path" "$out" "file $p/github.com/owner/my-repo.yml"
[ ! -s "$tmp/err" ] || fail "new path: unexpected notice: $(cat "$tmp/err")"

echo "version: 1" > "$repo/.sdd-kit.yml"
expect "repo file wins over user-side" "$(bash "$s" "$repo")" "file $repo/.sdd-kit.yml"

# --trusted: the default branch's committed .sdd-kit.yml, never the working tree's
g(){ git -C "$repo" -c user.name=t -c user.email=t@example.com "$@"; }
echo "version: 1  # main" > "$repo/.sdd-kit.yml"; g add .sdd-kit.yml; g commit -q -m cfg
set +e; bash "$s" --trusted "$repo" >/dev/null 2>&1; rc=$?; set -e
expect "trusted without origin/HEAD" "$rc" "3"
g update-ref refs/remotes/origin/main HEAD; g symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
echo "version: 1  # pr head" > "$repo/.sdd-kit.yml"
out=$(bash "$s" --trusted "$repo" 2>/dev/null); f=${out#file }
expect "trusted path" "$out" "file $repo/.git/sdd-kit/trusted-config.yml"
grep -q "# main" "$f" || fail "trusted config must be the default branch version"
g rm -q --cached .sdd-kit.yml; g commit -q -m rm; g update-ref refs/remotes/origin/main HEAD
expect "trusted, no committed file: user-side" "$(bash "$s" --trusted "$repo")" "file $p/github.com/owner/my-repo.yml"
echo "version: 1" > "$repo/.sdd-kit.yml"

echo "version: 1" > "$tmp/explicit.yml"
expect "env wins" "$(SDD_KIT_PROJECT_CONFIG="$tmp/explicit.yml" bash "$s" "$repo")" "file $tmp/explicit.yml"
SDD_KIT_PROJECT_CONFIG="$tmp/missing.yml" bash "$s" "$repo" >/dev/null 2>&1 && fail "env pointing to a missing file: expected exit 1"

mkdir -p "$repo/sub"; expect "subdirectory" "$(bash "$s" "$repo/sub")" "file $repo/.sdd-kit.yml"
set +e; bash "$s" "$tmp" >/dev/null 2>&1; rc=$?; set -e
expect "not a git tree exit" "$rc" "2"

echo "PASS: project-config"
