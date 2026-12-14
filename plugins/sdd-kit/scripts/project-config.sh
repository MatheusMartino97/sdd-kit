#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# sdd-kit: resolve which project config to use (reference/config.md, step 1).
# Usage: project-config.sh [repo dir]   (default: current directory)
# Prints one line:
#   file <path>      a config file exists; load it
#   derived <path>   no file; derive defaults, and <path> is where to save them (outside the repo)
# Exit 2 when the directory is not inside a git work tree.
set -euo pipefail

dir="${1:-.}"
root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || { echo "project-config: not a git work tree: $dir" >&2; exit 2; }
base="${XDG_CONFIG_HOME:-$HOME/.config}/sdd-kit/projects"

if [ -n "${SDD_KIT_PROJECT_CONFIG:-}" ]; then
  [ -f "$SDD_KIT_PROJECT_CONFIG" ] || { echo "project-config: SDD_KIT_PROJECT_CONFIG points to a missing file: $SDD_KIT_PROJECT_CONFIG" >&2; exit 1; }
  echo "file $SDD_KIT_PROJECT_CONFIG"; exit 0
fi
if [ -f "$root/.sdd-kit.yml" ]; then echo "file $root/.sdd-kit.yml"; exit 0; fi

url=$(git -C "$root" remote get-url origin 2>/dev/null || true)
if [ -n "$url" ]; then
  # git@host:owner/repo.git | https://host/owner/repo(.git) | ssh://git@host/owner/repo.git -> owner/repo
  path=$(printf '%s' "$url" | sed -E 's#\.git$##; s#^[a-z+]+://[^/]+/##; s#^[^@/]+@[^:]+:##')
  slug=$(printf '%s' "$path" | tr 'A-Z' 'a-z' | awk -F/ 'NF>=2{print $(NF-1)"/"$NF; next}{print "local/"$0}')
else
  slug="local/$(basename "$root" | tr 'A-Z' 'a-z')"
fi
target="$base/$slug.yml"
if [ -f "$target" ]; then echo "file $target"; else echo "derived $target"; fi
