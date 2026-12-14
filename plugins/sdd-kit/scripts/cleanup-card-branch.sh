#!/usr/bin/env bash
# Removes a merged card's worktree, then its local and remote branch. Usage: cleanup-card-branch.sh <branch> [worktree]
# The worktree goes first: git refuses to delete a branch a worktree has checked out.
set -euo pipefail
branch="$1"; worktree="${2:-}"
[ -z "$worktree" ] || git worktree remove "$worktree"
git branch -D "$branch"
if [ -n "$(git ls-remote --heads origin "$branch")" ]; then git push -q origin --delete "$branch"; fi
