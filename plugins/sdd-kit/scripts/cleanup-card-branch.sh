#!/usr/bin/env bash
# Usage: cleanup-card-branch.sh <branch>
# Deletes a merged card's local branch, removing first any worktree that has it checked out
# (git refuses to delete a checked-out branch). The remote branch is merge_pr's job.
set -euo pipefail
branch="$1"
worktree="$(git worktree list --porcelain | awk -v b="branch refs/heads/$branch" '/^worktree /{w=substr($0,10)} $0==b{print w}')"
[ -z "$worktree" ] || git worktree remove "$worktree"
git branch -D "$branch"
