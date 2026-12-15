#!/usr/bin/env bash
# Claude Code PreToolUse hook (hooks/hooks.json). Reads the hook JSON on stdin; the logic is in hard_gate.py.
# For the session that started an unattended run (`run-state.sh session-start`), denies the hard limits that
# stay human: production deploy (deploy.prod.command in any shell form, and deploy-to-prod shapes), secret,
# variable and credential changes, acceptance and `ship --prod`, messages to people (message-like tools by
# normalized name, @mentions, assignments, mail and webhook commands), shell-capable tools outside Bash,
# merges without a recorded authorization or touching implicit risk areas, pushes other than the card
# branch, and changes to the kit's run state, config and hooks. Other sessions pass through.
# Fails closed while an unattended session record exists: no python3, a crash, unreadable input or a corrupt
# record -> deny. With no record anywhere it passes. Output: nothing (allow) or a deny decision. Exit 0.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
input="$(cat)"
state="${XDG_STATE_HOME:-$HOME/.local/state}/sdd-kit/sessions"
common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
records() {
  compgen -G "$state/*.json" >/dev/null 2>&1 && return 0
  [ -n "$common" ] && compgen -G "$common/sdd-kit/sessions/*.json" >/dev/null 2>&1
}
deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"sdd-kit hard gate: %s while an unattended session record exists; failing closed. Fix it, or the user ends the session from their own terminal (run-state.sh session-end --session <id>)."}}\n' "$1"
}
if ! command -v python3 >/dev/null 2>&1; then
  records && deny "python3 not found"
  exit 0
fi
out="$(printf '%s' "$input" | python3 "$here/hard_gate.py" pretool 2>/dev/null)"; rc=$?
if [ "$rc" -ne 0 ] && [ -z "$out" ]; then
  records && deny "the gate crashed (exit $rc)"
  exit 0
fi
[ -n "$out" ] && printf '%s\n' "$out"
exit 0
