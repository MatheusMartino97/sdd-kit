#!/usr/bin/env bash
# Claude Code Stop hook (hooks/hooks.json). Reads the hook JSON on stdin; the logic is in hard_gate.py.
# Only for the session that owns an unattended run (record from `run-state.sh session-start`, card marker from
# `run-state.sh init --mode unattended --session <id>`): blocks the end of the session while the active card's
# pinned done_when commands are not all green on the head of the card branch. Lets it end when: this session
# has no unattended record, no active card, the card recorded a stop (run-state.sh block) or delivery, the card
# has no done_when, everything is green on that head, or the card already took 5 blocks (the cap is per card
# approval; the 5th block tells the agent to post `blocked: retry_budget`). Other sessions always pass.
# Fails closed (one block, never inside a stop-hook continuation) when python3 is missing or the record is
# unreadable. Output: nothing (allow) or {"decision":"block","reason":...}. Exit 0.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
input="$(cat)"
state="${XDG_STATE_HOME:-$HOME/.local/state}/sdd-kit/sessions"
block() {
  case "$input" in *'"stop_hook_active": true'*|*'"stop_hook_active":true'*) exit 0 ;; esac
  printf '{"decision":"block","reason":"sdd-kit stop guard: %s while an unattended session record exists. Fix it, or record the stop and end."}\n' "$1"
}
if ! command -v python3 >/dev/null 2>&1; then
  compgen -G "$state/*.json" >/dev/null 2>&1 && block "python3 not found"
  exit 0
fi
out="$(printf '%s' "$input" | python3 "$here/hard_gate.py" stop 2>/dev/null)"; rc=$?
if [ "$rc" -ne 0 ] && [ -z "$out" ]; then
  compgen -G "$state/*.json" >/dev/null 2>&1 && block "the guard crashed (exit $rc)"
  exit 0
fi
[ -n "$out" ] && printf '%s\n' "$out"
exit 0
