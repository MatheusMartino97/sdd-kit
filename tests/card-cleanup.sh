#!/usr/bin/env bash
# Criterion of pr-4: the cleanup ship runs after a merge leaves no worktree, no local and no
# remote card branch, and exits 0, when build put the card branch in a worktree.
set -euo pipefail
helper="$(cd "$(dirname "$0")/.." && pwd)/plugins/sdd-kit/scripts/cleanup-card-branch.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
git init -q --bare "$tmp/origin.git"
git clone -q "$tmp/origin.git" "$tmp/repo" 2>/dev/null
cd "$tmp/repo"
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
git push -q origin HEAD:main
git worktree add -q "$tmp/repo-card" -b sdd-kit/card
git -C "$tmp/repo-card" push -q origin sdd-kit/card
if ! bash "$helper" sdd-kit/card "$tmp/repo-card"; then echo "FAIL: cleanup exited non-zero"; exit 1; fi
[ ! -d "$tmp/repo-card" ] || { echo "FAIL: worktree still there"; exit 1; }
! git show-ref --verify -q refs/heads/sdd-kit/card || { echo "FAIL: local branch still there"; exit 1; }
[ -z "$(git ls-remote --heads origin sdd-kit/card)" ] || { echo "FAIL: remote branch still there"; exit 1; }
echo "PASS: card-cleanup"
