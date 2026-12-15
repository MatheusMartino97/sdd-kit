#!/usr/bin/env bash
# Stop hook (stop-guard.sh + hard_gate.py) and run-state.sh: the guard holds only the session that owns an
# unattended run, until the pinned done_when commands are green on the card branch head, a stop or a delivery
# is recorded, or 5 blocks per card approval; other sessions and attended runs pass. Also covers run-state.sh
# session-start/init pinning/verify/counter/block/end, card id validation and fail-closed. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
s="$root/plugins/sdd-kit/scripts"
rs="$s/run-state.sh"; guard="$s/stop-guard.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: stop-guard: $1"; exit 1; }
git init -q -b main "$tmp/repo" && cd "$tmp/repo"
g() { git -c user.name=t -c user.email=t@example.com "$@"; }
g commit -q --allow-empty -m base
git remote add origin https://github.com/example/app.git
git switch -q -c card/abc-1
mkdir -p "$tmp/cfg/sdd-kit"
printf 'autonomy: unattended\nmerge_authorizations: [{repo: github.com/example/app, target: dev, granted: "2026-12-15", words: "sim"}]\n' > "$tmp/cfg/sdd-kit/config.yml"
S=sess-1
stop() { printf '{"session_id":"%s","hook_event_name":"Stop","cwd":"%s","stop_hook_active":%s}' "${2:-$S}" "$tmp/repo" "${1:-false}" | bash "$guard"; }
blocks() { grep -q '"decision": *"block"' <<<"$1"; }

out=$(stop); [ -z "$out" ] || fail "no session: expected pass, got $out"

# card ids
for bad in .. ../x a/b ""; do
  rc=0; bash "$rs" init "$bad" --branch x 2>/dev/null >/dev/null || rc=$?; [ "$rc" = 64 ] || fail "card id '$bad' must be refused (64), got $rc"
done
[ ! -e .git/run.json ] || fail "card id .. wrote into .git"

printf 'Card\n\n```done_when\ntrue\n# comment\n\nfalse\n```\n' > "$tmp/card.md"
pin=$(python3 "$s/events.py" plan-hash --raw < "$tmp/card.md")
bash "$rs" init ABC-1 --branch card/abc-1 --mode attended --done-when /dev/null >/dev/null
out=$(stop); [ -z "$out" ] || fail "attended run: expected pass"

rc=0; bash "$rs" init ABC-1 --branch card/abc-1 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" 2>/dev/null || rc=$?
[ "$rc" = 1 ] || fail "unattended init without a session must exit 1, got $rc"
rc=0; bash "$rs" session-start --session "$S" --merge-target main 2>/dev/null || rc=$?
[ "$rc" = 5 ] || fail "target main without production_branch must be refused (5), got $rc"
bash "$rs" session-start --session "$S" --merge-target dev --production-branch main --prod-command './deploy.sh prod' >/dev/null
rc=0; bash "$rs" init ABC-1 --branch card/abc-1 --mode unattended --session "$S" --pin 000000000000 --pinned-text "$tmp/card.md" 2>"$tmp/err" || rc=$?
[ "$rc" = 4 ] && grep -q spec_contradiction "$tmp/err" || fail "a changed card must exit 4 (spec_contradiction), got $rc"
bash "$rs" init ABC-1 --branch card/abc-1 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" >/dev/null
[ "$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))))' "$(bash "$rs" dir ABC-1)/done_when.json")" = 2 ] \
  || fail "done_when comes from the pinned text (2 commands, comments and blanks dropped)"
rc=0; bash "$rs" init ABC-1 --branch card/abc-1 --mode attended 2>/dev/null || rc=$?
[ "$rc" = 1 ] || fail "attended init must not take over a card in an unattended run"
rc=0; bash "$rs" result ABC-1 0 true 2>/dev/null || rc=$?; [ "$rc" = 1 ] || fail "result is refused in an unattended run"

out=$(stop); blocks "$out" || fail "unattended, nothing run: expected block"
grep -q 'not run' <<<"$out" || fail "reason must list the commands not run"
out=$(stop false other-session); [ -z "$out" ] || fail "another session must pass through"
rc=0; bash "$rs" verify ABC-1 >/dev/null || rc=$?
[ "$rc" = 1 ] || fail "verify with a red command: expected exit 1, got $rc"
out=$(stop true); blocks "$out" || fail "stop_hook_active with a red command: expected block"
grep -q 'exit 1' <<<"$out" || fail "reason must name the red command's exit code"
grep -q 'stop-hook continuation' <<<"$out" || fail "reason must say it is inside a stop-hook continuation"

# tamper and changed card
printf 'Card v2\n\n```done_when\ntrue\n```\n' > "$tmp/card2.md"
rc=0; bash "$rs" verify ABC-1 --pinned-text "$tmp/card2.md" >/dev/null 2>&1 || rc=$?; [ "$rc" = 4 ] || fail "verify on a changed card: 4, got $rc"
d="$(bash "$rs" dir ABC-1)"; cp "$d/done_when.json" "$tmp/dw.bak"; echo '["true"]' > "$d/done_when.json"
rc=0; bash "$rs" verify ABC-1 >/dev/null 2>&1 || rc=$?; [ "$rc" = 4 ] || fail "verify on an edited done_when.json: 4, got $rc"
cp "$tmp/dw.bak" "$d/done_when.json"

# done_when lines pass the hard gate inside verify
printf 'x\n\n```done_when\n./deploy.sh prod\n```\n' > "$tmp/card3.md"
pin3=$(python3 "$s/events.py" plan-hash --raw < "$tmp/card3.md")
bash "$rs" init DEF-3 --branch card/def-3 --mode unattended --session "$S" --pin "$pin3" --pinned-text "$tmp/card3.md" >/dev/null
out=$(bash "$rs" verify DEF-3 || true); grep -q '^DENY 126' <<<"$out" || fail "a done_when line that deploys to prod must be denied by verify"
bash "$rs" end DEF-3

# green on the head, then a new head, then the cap of 5 per approval (re-init does not reset it)
printf 'Card\n\n```done_when\ntrue\n```\n' > "$tmp/card.md"; pin=$(python3 "$s/events.py" plan-hash --raw < "$tmp/card.md")
bash "$rs" init ABC-1 --branch card/abc-1 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" >/dev/null
bash "$rs" verify ABC-1 >/dev/null || fail "verify all green: expected exit 0"
out=$(stop); [ -z "$out" ] || fail "all green on head: expected pass, got $out"
g commit -q --allow-empty -m next
out=$(stop); blocks "$out" || fail "new head after green run: expected block"
bash "$rs" init ABC-1 --branch card/abc-1 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" >/dev/null
for n in 2 3 4 5; do out=$(stop true); blocks "$out" || fail "block $n of 5 expected"; done
grep -q 'last block' <<<"$out" || fail "5th block must say it is the last"
out=$(stop true); [ -z "$out" ] || fail "after 5 blocks: expected pass, got $out"

rc=0; bash "$rs" block ABC-1 not_a_reason 2>/dev/null || rc=$?
[ "$rc" = 64 ] || fail "block with an unknown reason: expected exit 64, got $rc"
bash "$rs" block ABC-1 ci_timeout "CI pending for 30 min"
out=$(stop); [ -z "$out" ] || fail "recorded stop: expected pass, got $out"
bash "$rs" init ABC-1 --branch card/abc-1 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" >/dev/null
out=$(stop); blocks "$out" || fail "resume after a stop gets a fresh cap"
bash "$rs" deliver ABC-1 abcdef1
out=$(stop); [ -z "$out" ] || fail "recorded delivery: expected pass"

for i in 1 2 3; do bash "$rs" counter ABC-1 ci_red inc >/dev/null || fail "counter $i within budget"; done
rc=0; bash "$rs" counter ABC-1 ci_red inc >/dev/null || rc=$?
[ "$rc" = 3 ] || fail "4th ci_red: expected exit 3 (budget), got $rc"
bash "$rs" counter ABC-1 resume_retries inc >/dev/null || fail "first resume retry is within budget"
rc=0; bash "$rs" counter ABC-1 resume_retries inc >/dev/null || rc=$?; [ "$rc" = 3 ] || fail "second resume retry: exit 3"

bash "$rs" end ABC-1
[ ! -f ".git/sdd-kit/sessions/$S.active" ] || fail "end must clear the session's card marker"
out=$(stop); [ -z "$out" ] || fail "no active card: pass"
# fail closed: corrupt record blocks once, never inside a continuation
echo '{bad' > "$XDG_STATE_HOME/sdd-kit/sessions/$S.json"; echo '{bad' > ".git/sdd-kit/sessions/$S.json"
out=$(stop); blocks "$out" || fail "corrupt record: expected one block"
out=$(stop true); [ -z "$out" ] || fail "corrupt record inside a continuation: pass"
bash "$rs" session-end --session "$S"
out=$(echo 'not json' | bash "$guard"); [ -z "$out" ] || fail "bad input with no session: expected pass"
echo "PASS: stop-guard"
