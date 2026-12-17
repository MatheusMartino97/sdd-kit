#!/usr/bin/env bash
# calibration.py turns event blocks into retro metrics.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cal="$root/plugins/sdd-kit/scripts/calibration.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
ev() { printf '<!-- sdd-kit:event v1 -->\\nkit: 0.3.0 · cmd: %s · state: %s · track: %s · proposed: %s · confirmed: %s%s' "$@"; }
check() { # check <name> <python asserts on d> ; reads the output from $out
  echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin)
$2" || fail "$1: $out"
}

# 1. Base metrics: three classified cards, outcomes, an even-count median.
cat > "$tmp/in.json" <<JSON
[{"card":"pr-1","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T10:00:00Z"},
 {"body":"$(ev build in_progress fix fix fix '')","created_at":"2026-12-14T10:05:00Z"},
 {"body":"$(ev review in_review fix fix fix '\noutcome: {review_blocker: 1, rework: 2, test_env_bug: 1}')","created_at":"2026-12-14T11:00:00Z"},
 {"body":"$(ev 'ship --prod' released fix fix fix '')","created_at":"2026-12-14T12:05:00Z"},
 {"body":"plain comment","created_at":"2026-12-14T12:06:00Z"}]},
 {"card":"pr-2","comments":[
 {"body":"$(ev flow captured standard fix standard '\nchange: {from: fix, to: standard, reason: user_choice}')","created_at":"2026-12-14T10:00:00Z"},
 {"body":"$(ev build in_progress standard fix standard '\nchange: {from: standard, to: architecture, reason: size}')","created_at":"2026-12-14T10:30:00Z"}]},
 {"card":"pr-3","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev build in_progress fix fix fix '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev 'ship --prod' released fix fix fix '')","created_at":"2026-12-14T13:00:00Z"}]}]
JSON
out="$(python3 "$cal" "$tmp/in.json")"
check base '
assert d["cards"]==3 and d["unclassified"]==0 and d["skipped_malformed"]==0, d
assert d["confirmed_without_change_pct"]==66.7, d
assert d["changes_by_reason"]=={"user_choice":1,"size":1}, d
assert d["reclassified_mid_work_pct"]==33.3, d
assert d["review_blockers_by_track"]["fix"]==1, d
assert d["rework"]==2 and d["test_env_bugs"]==1 and d["bug_rate_pct"]==33.3, d
assert d["median_lead_time_hours_by_track"]=={"fix":3.0}, d
assert d["owner_inputs_unmeasured_by_track"]=={}, d
'
out="$(python3 "$cal" < "$tmp/in.json")"
check stdin 'assert d["cards"]==3, d'
echo "PASS: calibration base metrics"

# 2. An event before classification (none/none) is not the classification event.
cat > "$tmp/pre.json" <<JSON
[{"card":"pr-4","comments":[
 {"body":"$(ev plan-cycle captured none none none '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev flow captured standard fix standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"pr-5","comments":[
 {"body":"$(ev plan-cycle captured none none none '')","created_at":"2026-12-14T08:00:00Z"}]}]
JSON
out="$(python3 "$cal" "$tmp/pre.json")"
check pre-classification '
assert d["cards"]==1 and d["unclassified"]==1, d
assert d["confirmed_without_change_pct"]==0.0, d
'
echo "PASS: calibration classification event"

# 3. Mid-work reclassification counts cards, not changes; a change without a reason is not counted.
cat > "$tmp/mid.json" <<JSON
[{"card":"a","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev build in_progress standard fix fix '\nchange: {from: fix, to: standard, reason: size}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev build in_progress architecture fix fix '\nchange: {from: standard, to: architecture, reason: risk_area}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"b","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev build in_progress standard fix fix '\nchange: {from: fix, to: standard}')","created_at":"2026-12-14T09:00:00Z"}]}]
JSON
out="$(python3 "$cal" "$tmp/mid.json" 2>"$tmp/mid.err")"
check mid-work '
assert d["cards"]==2, d
assert d["reclassified_mid_work_pct"]==50.0, d
assert d["changes_by_reason"]=={"size":1,"risk_area":1}, d
assert d["confirmed_without_change_pct"]==0.0, d
'
grep -q 'card b.*reason' "$tmp/mid.err" || fail "missing reason not reported: $(cat "$tmp/mid.err")"
echo "PASS: calibration mid-work by card"

# 4. A marker anywhere in the body is read; a malformed block is counted and reported.
cat > "$tmp/bad.json" <<JSON
[{"card":"c","comments":[
 {"body":"Resumo da etapa.\n$(ev flow captured fix fix fix '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"<!-- sdd-kit:event v1 -->\nkit 0.3.0 cmd flow","created_at":"2026-12-14T08:30:00Z"}]}]
JSON
out="$(python3 "$cal" "$tmp/bad.json" 2>"$tmp/bad.err")"
check malformed 'assert d["cards"]==1 and d["skipped_malformed"]==1, d'
grep -q 'card c, created_at 2026-12-14T08:30:00Z' "$tmp/bad.err" || fail "malformed block not reported: $(cat "$tmp/bad.err")"
echo "PASS: calibration malformed blocks"

# 5. Local JSONL lines merge into the matching card events; a line without card is reported.
cat > "$tmp/loc.json" <<JSON
[{"card":"d","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev build in_progress standard fix fix '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard fix fix '')","created_at":"2026-12-14T10:00:00Z"}]}]
JSON
cat > "$tmp/loc.jsonl" <<'JSONL'
{"card":"d","ts":"2026-12-14T09:00:02Z","change":{"from":"fix","to":"standard","reason":"scope_change"}}
{"card":"d","ts":"2026-12-14T10:00:01Z","outcome":{"review_blocker":2,"rework":1,"test_env_bug":0}}
{"ts":"2026-12-14T10:00:01Z","outcome":{"rework":5}}
JSONL
out="$(python3 "$cal" "$tmp/loc.json" --jsonl "$tmp/loc.jsonl" 2>"$tmp/loc.err")"
check jsonl '
assert d["cards"]==1, d
assert d["changes_by_reason"]=={"scope_change":1}, d
assert d["reclassified_mid_work_pct"]==100.0, d
assert d["review_blockers_by_track"]=={"standard":2}, d
assert d["rework"]==1, d
'
grep -q 'jsonl line 3: missing card' "$tmp/loc.err" || fail "bad jsonl line not reported: $(cat "$tmp/loc.err")"
echo "PASS: calibration comments + jsonl"

# 5b. owner_inputs: newest review event per card (cumulative), summed per track, median (not mean)
#     only over measured cards; 0 is measured; a card without the key or with a value that is not
#     a count (<n>, 5000 digits, -1, non-ASCII digit, true) is not read as zero. A bad value of
#     another outcome key still counts as 0.
cat > "$tmp/own.json" <<JSON
[{"card":"o1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {review_blocker: 0, owner_inputs: 3}')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"o2","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {review_blocker: 1, owner_inputs: 5}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {review_blocker: 0, owner_inputs: 1}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"o3","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {review_blocker: 0}')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"o4","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: 2}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: <n>}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"o5","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard "\\noutcome: {owner_inputs: $(printf '1%.0s' $(seq 5000))}")","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"o6","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {review_blocker: x, owner_inputs: 0}')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"o7","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: -1}')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"o8","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: ٣}')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"j1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"j2","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"j3","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"j4","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"u1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: 1}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: unknown}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"k1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: 2}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {review_blocker: 0}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"j5","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"l1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev pr in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T10:00:05Z"}]},
 {"card":"l2","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev pr in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T10:00:05Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T11:00:05Z"}]},
 {"card":"l3","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev pr in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T10:00:05Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T11:00:05Z"}]},
 {"card":"z1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: 2}')","created_at":"2026-12-14T10:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T11:00:00Z"}]},
 {"card":"d2","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev ship delivered standard standard standard '\napproved: abc123')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"a1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev pr in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T10:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-15T10:00:00Z"}]},
 {"card":"d3","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev build in_progress standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"d4","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev accept accepted standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"p1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev build in_progress standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"r1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev ship released standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"j6","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"m1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: 2}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev ship in_review standard standard standard '\noutcome: {test_env_bug: 0}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"f2","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review fix fix fix '\noutcome: {owner_inputs: 1}')","created_at":"2026-12-14T09:00:00Z"},
 {"body":"$(ev review in_review fix fix fix '\noutcome: {review_blocker: 0}')","created_at":"2026-12-14T10:00:00Z"}]},
 {"card":"f1","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review fix fix fix '\noutcome: {owner_inputs: 7}')","created_at":"2026-12-14T09:00:00Z"}]}]
JSON
cat > "$tmp/own.jsonl" <<'JSONL'
{"card":"j1","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":0}}
{"card":"j2","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":true}}
{"card":"j3","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":-1}}
{"card":"j5","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":"unknown"}}
{"card":"l1","ts":"2026-12-14T10:00:00Z","outcome":{"owner_inputs":0}}
{"card":"l2","ts":"2026-12-14T10:00:00Z","outcome":{"owner_inputs":1}}
{"card":"l2","ts":"2026-12-14T11:00:00Z","outcome":{"owner_inputs":3}}
{"card":"l3","ts":"2026-12-14T10:00:00Z","outcome":{"owner_inputs":2}}
{"card":"z1","ts":"2026-12-14T10:30:00Z","approved":"abc"}
{"card":"a1","ts":"2026-12-14T10:00:01Z","outcome":{"owner_inputs":1}}
{"card":"d3","ts":"2026-12-14T10:00:00Z","approved":"abc123"}
{"card":"j6","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":10000000000}}
{"card":"j4","ts":"2026-12-14T09:00:01Z","outcome":{"review_blocker":-1,"rework":1.5,"owner_inputs":2.0}}
JSONL
out="$(python3 "$cal" "$tmp/own.json" --jsonl "$tmp/own.jsonl" 2>"$tmp/own.err")" || fail "owner_inputs case crashed: $(cat "$tmp/own.err")"
check owner_inputs '
assert d["owner_inputs_by_track"]=={"standard":9,"fix":8}, d
assert d["median_owner_inputs_by_track"]=={"standard":1,"fix":4}, d
assert d["owner_inputs_measured_cards"]==9, d
assert d["owner_inputs_unmeasured_by_track"]=={"standard":19}, d
assert d["review_blockers_by_track"]=={"standard":1,"fix":0}, d
assert d["rework"]==0, d
'
for bad in "'<n>'" "'1111111111" "'-1'" "'٣'" "True" "-1 is" "2.0 is"; do
  grep -qF -- "owner_inputs $bad" "$tmp/own.err" || fail "owner_inputs $bad not reported: $(cat "$tmp/own.err")"
done
grep -qF "outcome review_blocker 'x' is not a count, counted as 0" "$tmp/own.err" || fail "bad review_blocker not reported"
grep -qF "outcome review_blocker -1 is not a count, counted as 0" "$tmp/own.err" || fail "negative review_blocker not reported"
grep -qF "outcome rework 1.5 is not a count, counted as 0" "$tmp/own.err" || fail "float rework not reported"
# count bound: 999999999 is a count as int and as text, 1000000000 is not
cat > "$tmp/edge.json" <<JSON
[{"card":"e1","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '\noutcome: {owner_inputs: 999999999}')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"e2","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]},
 {"card":"e3","comments":[
 {"body":"$(ev flow captured standard standard standard '')","created_at":"2026-12-14T08:00:00Z"},
 {"body":"$(ev review in_review standard standard standard '')","created_at":"2026-12-14T09:00:00Z"}]}]
JSON
printf '%s\n' '{"card":"e2","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":999999999}}' '{"card":"e3","ts":"2026-12-14T09:00:01Z","outcome":{"owner_inputs":1000000000}}' > "$tmp/edge.jsonl"
out="$(python3 "$cal" "$tmp/edge.json" --jsonl "$tmp/edge.jsonl" 2>"$tmp/edge.err")" || fail "count bound case crashed"
check owner_inputs_bound '
assert d["owner_inputs_by_track"]=={"standard":1999999998}, d
assert d["owner_inputs_unmeasured_by_track"]=={"standard":1}, d
'
grep -qF "owner_inputs 1000000000 is not a count" "$tmp/edge.err" || fail "1000000000 accepted as a count"
grep -qF "card r1: owner_inputs no review event; card not measured" "$tmp/own.err" || fail "released standard card without review not reported"
for c in d2 d3 d4; do
  grep -qF "card $c: owner_inputs no review event; card not measured" "$tmp/own.err" || fail "shipped standard card $c without review not reported"
done
grep -qF "card p1:" "$tmp/own.err" && fail "card still in build reported as unmeasured"
grep -qF "card l1:" "$tmp/own.err" && fail "local count merged one event early was lost"
grep -qF "owner_inputs 10000000000 is not a count" "$tmp/own.err" || fail "huge JSON int accepted as a count"
grep -qF "card l2:" "$tmp/own.err" && fail "local count of a second review in a row was lost"
grep -qF "card l3: owner_inputs key missing (event review at 2026-12-14T11:00:05Z)" "$tmp/own.err" || fail "two reviews without a count fell back to an older local count"
grep -qF "card z1: owner_inputs key missing" "$tmp/own.err" || fail "an unrelated local line revived an older comment count"
grep -qF "card a1: owner_inputs key missing (event review at 2026-12-15T10:00:00Z)" "$tmp/own.err" || fail "a later review without a count reused the older local count"
grep -qF "card k1: owner_inputs key missing (event review at 2026-12-14T10:00:00Z); card not measured" "$tmp/own.err" || fail "newer review without the key fell back to an older count"
grep -qF "card u1: owner_inputs unknown or invalid (event review at 2026-12-14T10:00:00Z); card not measured" "$tmp/own.err" || fail "unknown after a count not reported"
grep -qF "owner_inputs 'unknown'" "$tmp/own.err" && fail "the typed marker unknown was reported as a bad value"
echo "PASS: calibration owner_inputs"

# 6. Bad arguments: usage on stderr, exit 2.
for args in "--bogus" "$tmp/in.json $tmp/pre.json" "--jsonl"; do
  rc=0; python3 "$cal" $args >/dev/null 2>"$tmp/args.err" || rc=$?
  [ "$rc" = 2 ] || fail "args '$args': expected exit 2, got $rc"
  grep -q usage "$tmp/args.err" || fail "args '$args': no usage on stderr"
done
echo "PASS: calibration bad arguments"
