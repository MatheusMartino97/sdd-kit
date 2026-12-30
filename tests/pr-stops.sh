#!/usr/bin/env bash
# The `stop` line of an event: rendered only when valid, no effect on the card state, counted by calibration.py.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
k="$root/plugins/sdd-kit"; ev="$k/scripts/events.py"; cal="$k/scripts/calibration.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: pr-stops: $1"; exit 1; }
render() { python3 "$ev" render --kit 0.7.0 --cmd "$1" --state "$2" --track standard --proposed standard --confirmed standard "${@:3}"; }

ok1='stop={round: 1, stops: estrutural/plano}'; ok2='stop={round: 2, stops: discordo/comentario+mesma_pessoa/revisao}'
render follow in_review --line "$ok1" > "$tmp/s1" || fail "one stop refused"
grep -qxF 'stop: {round: 1, stops: estrutural/plano}' "$tmp/s1" || fail "stop line: $(cat "$tmp/s1")"
render follow in_review --line "$ok2" > "$tmp/s2" || fail "two stops in one round refused"
for bad in '{round: 1, stops: outro/plano}' '{round: 1, stops: escopo/ninguem}' '{round: 0, stops: escopo/plano}' '{round: x, stops: escopo/plano}' \
           '{round: 1, stops: }' '{round: 1, stops: escopo}' '{round: 1, stops: escopo/plano+}' '{stops: escopo/plano}' 'escopo/plano' '{round: 1, stops: escopo/plano} texto'; do
  rc=0; render follow in_review --line "stop=$bad" >/dev/null 2>"$tmp/err" || rc=$?
  [ "$rc" = 2 ] && grep -q stop "$tmp/err" || fail "'$bad' must exit 2, got $rc: $(cat "$tmp/err")"
done

# the follow event repeats the state it read: nothing else of the card changes
render build in_review --owner-branch b --owner-session s1 --owner-since 2026-01-01T00:00:00Z --checks 'plan-check pass · plan 0123456789ab' > "$tmp/b1"
sed 's#escopo/plano#nada/nada#; s#estrutural/plano#nada/nada#' "$tmp/s1" > "$tmp/s3"   # invalid, already posted
list() { python3 - "$@" <<'PY'
import json, sys
print(json.dumps([{"author": "u", "body": open(f).read(), "created_at": f"2026-01-01T0{i}:00:00Z"} for i, f in enumerate(sys.argv[1:], 1)]))
PY
}
facts() { list "$@" | python3 "$ev" parse --authorized u | python3 -c 'import json,sys
d=json.load(sys.stdin); assert not d["malformed"], d["malformed"]
print(json.dumps([d["state"], d["owner"], d["pin"], [d["events"][-1].get(k) for k in ("track","proposed","confirmed")]]))'; }
before=$(facts "$tmp/b1"); grep -q 0123456789ab <<<"$before" && grep -q s1 <<<"$before" || fail "fixture: $before"
[ "$(facts "$tmp/b1" "$tmp/s1")" = "$before" ] || fail "a follow event changed the card facts"
[ "$(facts "$tmp/b1" "$tmp/s3")" = "$before" ] || fail "an invalid stop already posted changed the card facts"

# metrics
{ printf '[{"card":"a","comments":'; list "$tmp/b1" "$tmp/s1" "$tmp/s2" "$tmp/s3"; printf '}]'; } > "$tmp/in.json"
python3 "$cal" "$tmp/in.json" > "$tmp/out" 2>"$tmp/err"
python3 - "$tmp/out" <<'PY' || fail "metrics: $(cat "$tmp/out")"
import json, sys
d = json.load(open(sys.argv[1]))
assert d["follow_stops_by_kind"] == {"estrutural": 1, "discordo": 1, "mesma_pessoa": 1}, d
assert d["follow_stops_by_origin"] == {"plano": 1, "comentario": 1, "revisao": 1}, d
PY
grep -q 'stop' "$tmp/err" || fail "an invalid stop must be warned about"

c="$k/adapters/CONTRACT.md"
grep -qF '`merged`, `counters` and `stop` lines also always go on the card' "$c" || fail "CONTRACT.md: stop always goes on the card"
grep -qF 'stop: {round: <n>, stops: <kind>/<origin>' "$c" || fail "CONTRACT.md: stop line format"
echo "pr-stops: green"
