#!/usr/bin/env bash
# pr_follow.py session-start / stop (hooks/hooks.json) and the hard gate's follow-up denials: the reminder lists a PR
# without a live watch and a pending retro; the Stop guard asks once, only in the session that follows. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
s="$root/plugins/sdd-kit/scripts"; rs="$s/run-state.sh"; pf="$s/pr_follow.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: pr-follow-hooks: $1"; exit 1; }
git init -q -b main "$tmp/repo"; cd "$tmp/repo"
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base

# run the commands exactly as hooks.json declares them
cmd() { python3 -c 'import json,sys
for g in json.load(open(sys.argv[1]))["hooks"][sys.argv[2]]:
    assert sys.argv[2] != "SessionStart" or "matcher" not in g
    for h in g["hooks"]:
        if "pr_follow.py" in h["command"]: print(h["command"])' "$root/plugins/sdd-kit/hooks/hooks.json" "$1"; }
start_cmd="$(cmd SessionStart)"; stop_cmd="$(cmd Stop)"
[ -n "$start_cmd" ] && [ -n "$stop_cmd" ] || fail "hooks.json does not call pr_follow.py in SessionStart and Stop"
export CLAUDE_PLUGIN_ROOT="$root/plugins/sdd-kit"
hook() { local rc=0; bash -c "$1" 2>/dev/null || rc=$?; [ "$rc" = 0 ] || fail "hook exit $rc"; }
begin() { printf '{"session_id":"%s","cwd":"%s"}' "${1:-s9}" "$tmp/repo" | hook "$start_cmd"; }
stop() { printf '{"session_id":"%s","cwd":"%s","stop_hook_active":%s}' "${1:-s1}" "$tmp/repo" "${2:-false}" | hook "$stop_cmd"; }
quiet() { [ -z "$2" ] || fail "$1: expected silence, got $2"; }
has() { grep -qF -- "$3" <<<"$2" || fail "$1: missing '$3' in: $2"; }
ctx() { python3 -c 'import json,sys
h=json.load(sys.stdin)["hookSpecificOutput"]; assert h["hookEventName"]=="SessionStart"; print(h["additionalContext"])'; }
beat() { # beat <card> <minutes ago> <poll> <pid>
  python3 - "$@" <<'PY'
import json, sys
from datetime import datetime, timedelta, timezone
c, ago, poll, pid = sys.argv[1:]
at = (datetime.now(timezone.utc) - timedelta(minutes=int(ago))).isoformat()
json.dump({"sessao": "s1", "repo": "o/r", "pr": 7, "pid": int(pid), "em": at, "poll": int(poll)}, open(f".git/sdd-kit/{c}/follow.beat", "w"))
PY
}

quiet "no follow-up, start" "$(begin)"; quiet "no follow-up, stop" "$(stop)"
bash "$rs" follow-start ENG-1 --repo o/r --pr 7 --session s1 >/dev/null
printf '{"comentarios":[{"id":"issue:1","autor":"ana","criado":"2026-01-01T10:00:00Z","pede_mudanca":true,"veredito":"discordo","causa":"x","espera":true}]}' > "$tmp/r.json"
bash "$rs" follow-round ENG-1 --file "$tmp/r.json" >/dev/null
out="$(begin | ctx)"
has "no watch" "$out" "PR o/r#7 (card eng-1) sem vigia; 1 comentários em espera"; has "how to resume" "$out" "/sdd-kit:follow eng-1"

# the guard: once, only the session of the newest `inicio`
out="$(stop)"; has "stop blocks" "$out" '"decision": "block"'; has "stop names the PR" "$out" "o/r#7"; has "stop says how" "$out" "/sdd-kit:follow eng-1"
quiet "stop continuation" "$(stop s1 true)"; quiet "another session" "$(stop s2)"
bash "$rs" follow-start ENG-2 --repo o/r --pr 8 --session s1 >/dev/null
out="$(stop)"; has "two PRs, one block" "$out" "o/r#8"; has "two PRs, one block" "$out" "o/r#7"
[ "$(grep -c decision <<<"$out")" = 1 ] || fail "more than one block"
bash "$rs" follow-end ENG-2 --outcome closed

# heartbeat: alive = younger than 3 polls and the process exists
beat eng-1 1 60 $$; quiet "live, start" "$(begin)"; quiet "live, stop" "$(stop)"
beat eng-1 4 60 $$; [ -n "$(begin)" ] || fail "an old heartbeat must be listed"
beat eng-1 10 300 $$; quiet "poll 300, 10 min" "$(stop)"
beat eng-1 16 300 $$; [ -n "$(stop)" ] || fail "poll 300, 16 min must block"
beat eng-1 0 60 999999999; [ -n "$(stop)" ] || fail "a dead process must block"

# dispensado silences both; --retomar brings them back
bash "$rs" follow-end ENG-1 --outcome dispensado
quiet "dismissed, start" "$(begin)"; quiet "dismissed, stop" "$(stop)"
bash "$rs" follow-start ENG-1 --repo o/r --pr 7 --session s1 --retomar >/dev/null
[ -n "$(begin)" ] && [ -n "$(stop)" ] || fail "--retomar must bring the reminder and the guard back"

# merged: the retro is pending until it is recorded
bash "$rs" follow-end ENG-1 --outcome merged --sha abc1234
out="$(begin | ctx)"; has "retro pending" "$out" "retro do PR o/r#7 (card eng-1) pendente: /sdd-kit:retro pr 7"
quiet "merged, stop" "$(stop)"
echo retro > "$tmp/retro.md"; bash "$rs" follow-retro ENG-1 --file "$tmp/retro.md"; quiet "retro done" "$(begin)"

# at most 5; a broken history stays silent, and does not hide the others
for i in 1 2 3 4 5 6 7; do bash "$rs" follow-start "many-$i" --repo o/r --pr "1$i" --session s1 >/dev/null; done
[ "$(begin | ctx | grep -c 'sem vigia')" = 5 ] || fail "the reminder lists at most 5"
echo 'not json' > .git/sdd-kit/many-1/follow.jsonl; [ "$(begin | ctx | grep -c 'sem vigia')" = 5 ] || fail "a broken history hides the others"
quiet "unreadable input, stop" "$(printf 'x{' | hook "$stop_cmd")"; quiet "unreadable input, start" "$(printf '[]' | hook "$start_cmd")"
quiet "outside a repo" "$(printf '{"session_id":"s1","cwd":"%s"}' "$tmp" | (cd "$tmp" && hook "$stop_cmd"))"

# hard gate: reopening and dismissing are the user's
git remote add origin https://github.com/example/app.git
mkdir -p "$tmp/cfg/sdd-kit"
printf 'autonomy: unattended\nmerge_authorizations: [{repo: github.com/example/app, target: dev, granted: "2026-12-15", words: "sim"}]\n' > "$tmp/cfg/sdd-kit/config.yml"
gate() { python3 "$s/hard_gate.py" check-command --session un-1 --cwd "$tmp/repo" -- "$1" >/dev/null 2>&1 && echo ok || echo no; }
R="bash $rs"
again="$R follow-start ENG-1 --repo o/r --pr 7 --session un-1 --retomar"; drop="$R follow-end ENG-1 --outcome dispensado"
[ "$(gate "$again")$(gate "$drop")" = okok ] || fail "with the user present both are allowed"
bash "$rs" session-start --session un-1 --merge-target dev --production-branch main >/dev/null
[ "$(gate "$again")" = no ] || fail "unattended --retomar must be denied"
[ "$(gate "$drop")" = no ] || fail "unattended dispensado must be denied"
[ "$(gate "$R follow-end ENG-1 --outcome=dispensado")" = no ] || fail "unattended --outcome=dispensado must be denied"
[ "$(gate "$R follow-start ENG-1 --repo o/r --pr 7 --session un-1 \$X")" = no ] || fail "a computed option must be denied"
# an outcome counts unattended only when the watch read it, for the current PR, or ship delivered the card
end="$R follow-end ENG-1 --outcome merged --sha abc1234"; o=.git/sdd-kit/eng-1/follow.outcome
[ "$(gate "$end")" = no ] || fail "unattended merged that nothing confirms must be denied"
printf '{"repo":"o/r","pr":6,"outcome":"merged"}' > "$o"; [ "$(gate "$end")" = no ] || fail "the outcome of another PR must not count"
printf '{"repo":"o/r","pr":7,"outcome":"closed"}' > "$o"; [ "$(gate "$end")" = no ] || fail "another outcome must not count"
printf '{"repo":"o/r","pr":7,"outcome":"merged"}' > "$o"; [ "$(gate "$end")" = ok ] || fail "the outcome the watch read must count"
rm "$o"; echo '{}' > .git/sdd-kit/eng-1/delivered.json; [ "$(gate "$end")" = ok ] || fail "a delivered card must count"
for c in "$R follow-start ENG-1 --repo o/r --pr 7 --session un-1" \
         "python3 $pf watch ENG-1 --poll 60" "cat .git/sdd-kit/eng-1/follow.jsonl"; do
  [ "$(gate "$c")" = ok ] || fail "unattended must allow: $c"; done
[ "$(gate "echo x >> .git/sdd-kit/eng-1/follow.jsonl")" = no ] || fail "unattended writes to follow.jsonl must be denied"
echo "pr-follow-hooks: green"
