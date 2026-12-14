#!/usr/bin/env bash
# Usage: cleanup-card-branch.sh <branch> [--force]
# Deletes a merged card's local branch, removing first any linked worktree that has it checked out
# (git refuses to delete a checked-out branch). The remote branch is merge_pr's job.
# Exit 3: the worktree has untracked or modified files (listed); rerun with --force only after the user agrees to discard them.
set -euo pipefail
branch="$1"; force="${2:-}"
worktree="$(git worktree list --porcelain | awk -v b="branch refs/heads/$branch" 'NR>1 && /^worktree /{w=substr($0,10)} $0==b && w{print w}')"
if [ -n "$worktree" ]; then
  dirty="$(git -C "$worktree" status --porcelain)"
  if [ -n "$dirty" ] && [ "$force" != "--force" ]; then
    echo "cleanup: $worktree has files that would be lost:" >&2; echo "$dirty" >&2; exit 3
  fi
  git worktree remove ${force:+--force} "$worktree"
fi
git branch -D "$branch"
