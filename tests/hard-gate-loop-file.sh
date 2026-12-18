#!/usr/bin/env bash
# The hard gate lets an unattended session write its review-loop history through
# `run-state.sh loop-add <card> <loop> --line-file <file>` (the only form the skills use), and the
# line is written. A direct write to the history stays denied. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
s="$root/plugins/sdd-kit/scripts"
rs="$s/run-state.sh"; gate="$s/hard-gate.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: hard-gate-loop-file: $1"; exit 1; }
git init -q -b main "$tmp/repo" && cd "$tmp/repo"
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
git remote add origin git@github.com:Example/App.git
git update-ref refs/remotes/origin/dev HEAD
git branch card/abc-2
mkdir -p "$tmp/cfg/sdd-kit"
printf 'version: 1\nautonomy: unattended\nmerge_authorizations:\n  - repo: github.com/example/app\n    target: dev\n    granted: "2026-12-15"\n    words: "pode mergear na dev"\n' > "$tmp/cfg/sdd-kit/config.yml"
S=sess-main
bashcmd() { python3 -c 'import json,sys; print(json.dumps({"session_id":sys.argv[1],"hook_event_name":"PreToolUse","cwd":sys.argv[2],"tool_name":"Bash","tool_input":{"command":sys.argv[3]}}))' "$S" "$tmp/repo" "$1" | bash "$gate"; }
printf './scripts/deploy.sh prod\n' > "$tmp/prod"
bash "$rs" session-start --session "$S" --merge-target dev --production-branch main --prod-command-file "$tmp/prod" >/dev/null
printf '## Como verificar\n\n```done_when\ntrue\n```\n' > "$tmp/card.md"
pin=$(python3 "$s/events.py" plan-hash --raw < "$tmp/card.md")
bash "$rs" init ABC-2 --branch card/abc-2 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" >/dev/null

line="$tmp/line.json"
printf '%s\n' '{"rodada": 1, "origem": "revisor", "revisor": "A", "revisor_status": "ran", "id": null, "severidade": null, "estado": null, "sobre_correcao": null}' > "$line"
out=$(bashcmd "bash $rs loop-add ABC-2 review --line-file $line"); [ -z "$out" ] || fail "unattended: loop-add --line-file must pass the gate -> $out"
bash "$rs" loop-add ABC-2 review --line-file "$line" || fail "unattended: loop-add --line-file must run"
[ "$(bash "$rs" loop-next ABC-2 review)" = 2 ] || fail "unattended: the --line-file line must be written"
out=$(bashcmd "cp $line .git/sdd-kit/abc-2/review-loop/review.jsonl"); grep -q '"permissionDecision": *"deny"' <<<"$out" || fail "a direct write to the history must stay denied"
echo "PASS: hard-gate-loop-file"
