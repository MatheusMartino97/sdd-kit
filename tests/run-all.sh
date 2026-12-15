#!/usr/bin/env bash
# The single test list: runs every tests/*.sh except itself, reports each, exits 1 if any failed.
# Called by scripts/gate.sh and the CI tests job. A new test file is picked up with no list to edit.
set -uo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
failed=()
for t in "$dir"/*.sh; do
  [ "$(basename "$t")" = "run-all.sh" ] && continue
  if bash "$t"; then :; else failed+=("$(basename "$t")"); fi
done
if [ "${#failed[@]}" -gt 0 ]; then echo "run-all: failed: ${failed[*]}" >&2; exit 1; fi
echo "run-all: green"
