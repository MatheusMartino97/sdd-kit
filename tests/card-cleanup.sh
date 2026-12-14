#!/usr/bin/env bash
# Cleanup after a merge leaves no worktree and no local card branch, and exits 0,
# when the card branch is checked out in a worktree. A dirty worktree stops with exit 3 and loses nothing.
set -euo pipefail
helper="$(cd "$(dirname "$0")/.." && pwd)/plugins/sdd-kit/scripts/cleanup-card-branch.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
git init -q "$tmp/repo" && cd "$tmp/repo"
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
git worktree add -q "$tmp/repo-card" -b sdd-kit/card
bash "$helper" sdd-kit/card || fail "cleanup exited non-zero"
[ ! -d "$tmp/repo-card" ] || fail "worktree still there"
! git show-ref --verify -q refs/heads/sdd-kit/card || fail "local branch still there"
git worktree add -q "$tmp/repo-dirty" -b sdd-kit/dirty
echo log > "$tmp/repo-dirty/build.log"
rc=0; bash "$helper" sdd-kit/dirty 2>/dev/null || rc=$?
[ "$rc" = 3 ] || fail "dirty worktree: expected exit 3, got $rc"
[ -f "$tmp/repo-dirty/build.log" ] || fail "dirty worktree: file lost without --force"
bash "$helper" sdd-kit/dirty --force || fail "--force exited non-zero"
[ ! -d "$tmp/repo-dirty" ] || fail "--force left the worktree"
echo "PASS: card-cleanup"
