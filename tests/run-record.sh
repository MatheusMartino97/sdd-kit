#!/usr/bin/env bash
# run-record.py: derive fields from events; append only valid, new, clean lines.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rr="$root/plugins/sdd-kit/scripts/run-record.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
ev() { printf '<!-- sdd-kit:event v1 -->\\nkit: 0.3.3 · cmd: %s · state: %s · track: standard · proposed: standard · confirmed: %s%s' "$@"; }

# 1. derive: stages used and skipped, hours to the pr event, owner_inputs from the review outcome.
cat > "$tmp/in.json" <<JSON
[{"card":"pr-9","comments":[
 {"body":"$(ev flow captured standard '')","created_at":"2026-12-17T10:00:00Z"},
 {"body":"$(ev groom ready standard '')","created_at":"2026-12-17T10:30:00Z"},
 {"body":"$(ev build in_progress standard '\nowner: {branch: b, session: user, since: 2026-12-17T11:00:00Z}')","created_at":"2026-12-17T11:00:00Z"},
 {"body":"$(ev pr in_review standard '')","created_at":"2026-12-17T13:30:00Z"},
 {"body":"$(ev review in_review standard '\noutcome: {review_blocker: 0, owner_inputs: 2}')","created_at":"2026-12-17T14:00:00Z"},
 {"body":"plain comment","created_at":"2026-12-17T14:01:00Z"}]}]
JSON
out="$(python3 "$rr" derive "$tmp/in.json" --track standard --no-ci 2>/dev/null)"
echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin)
assert d['skills_used']==['sdd-kit:flow','sdd-kit:groom','sdd-kit:build','sdd-kit:pr','sdd-kit:review'], d
assert d['skills_skipped']==['sdd-kit:design'], d
assert d['hours_to_draft_pr_green_ci']==3.5, d
assert d['owner_inputs_after_approval']==2, d" || fail "derive: $out"
out="$(python3 "$rr" derive "$tmp/in.json" --track standard --ci-green-at 2026-12-17T14:15:00Z)"
echo "$out" | python3 -c "import json,sys; assert json.load(sys.stdin)['hours_to_draft_pr_green_ci']==4.25" \
  || fail "derive --ci-green-at: $out"
# newest review event wins; no review event -> null; naive --ci-green-at -> exit 1; events without time are said.
python3 - "$tmp/in.json" > "$tmp/in2.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); c = d[0]["comments"]
c.insert(5, dict(c[4], body=c[4]["body"].replace("owner_inputs: 2", "owner_inputs: 5"), created_at="2026-12-17T15:00:00Z"))
print(json.dumps(d))
PY
python3 "$rr" derive "$tmp/in2.json" --track standard 2>/dev/null | python3 -c "import json,sys; assert json.load(sys.stdin)['owner_inputs_after_approval']==5" \
  || fail "derive: not the newest review event"
python3 - "$tmp/in.json" > "$tmp/in3.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d[0]["comments"] = [c for c in d[0]["comments"] if "cmd: review" not in c["body"]]
print(json.dumps(d))
PY
python3 "$rr" derive "$tmp/in3.json" --track standard 2>/dev/null | python3 -c "import json,sys; assert json.load(sys.stdin)['owner_inputs_after_approval'] is None" \
  || fail "derive: owner_inputs not null without a review event"
set +e; python3 "$rr" derive "$tmp/in.json" --track standard --ci-green-at 2026-12-17T14:15:00 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "derive: naive --ci-green-at exit $rc, want 1"
python3 - "$tmp/in.json" > "$tmp/in4.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d[0]["comments"][1].pop("created_at"); print(json.dumps(d))
PY
python3 "$rr" derive "$tmp/in4.json" --track standard 2>"$tmp/err" >/dev/null
grep -q "1 event(s) dropped" "$tmp/err" || fail "derive: dropped event was silent"
# an intake event days before flow is not this run: hours from classification, intake not in skills_used
python3 - "$tmp/in.json" > "$tmp/in5.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
d[0]["comments"].insert(0, {"body": "<!-- sdd-kit:event v1 -->\nkit: 0.3.3 · cmd: intake · state: captured · track: none · proposed: none · confirmed: none", "created_at": "2026-12-10T10:00:00Z"})
print(json.dumps(d))
PY
python3 "$rr" derive "$tmp/in5.json" --track standard --ci-green-at 2026-12-17T14:00:00Z 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin)
assert d['hours_to_draft_pr_green_ci']==4.0, d; assert 'sdd-kit:intake' not in d['skills_used'], d" || fail "derive: run window does not start at classification"
# trivial without a card: pr first (card born there), held flow and build after it -> hours from pr, nothing skipped
cat > "$tmp/triv.json" <<JSON
[{"card":"pr-7","comments":[
 {"body":"<!-- sdd-kit:event v1 -->\\nkit: 0.3.3 · cmd: pr · state: in_review · track: none · proposed: none · confirmed: none","created_at":"2026-12-17T12:00:00Z"},
 {"body":"<!-- sdd-kit:event v1 -->\\nkit: 0.3.3 · cmd: flow · state: captured · track: trivial · proposed: trivial · confirmed: trivial","created_at":"2026-12-17T12:20:00Z"},
 {"body":"<!-- sdd-kit:event v1 -->\\nkit: 0.3.3 · cmd: build · state: in_progress · track: trivial · proposed: trivial · confirmed: trivial","created_at":"2026-12-17T12:00:20Z"}]}]
JSON
python3 "$rr" derive "$tmp/triv.json" --track trivial --ci-green-at 2026-12-17T12:30:00Z 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin)
assert d['hours_to_draft_pr_green_ci']==0.5, d; assert d['skills_skipped']==[], d" || fail "derive: trivial without a card"
# an outcome owner_inputs that is not a count is null (never calibration's 0); a naive event time is exit 1
for v in two -1; do
  python3 - "$tmp/in.json" "$v" > "$tmp/in7.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for c in d[0]["comments"]:
    c["body"] = c["body"].replace("owner_inputs: 2", "owner_inputs: " + sys.argv[2])
print(json.dumps(d))
PY
  python3 "$rr" derive "$tmp/in7.json" --track standard --no-ci 2>"$tmp/err" | python3 -c "import json,sys
assert json.load(sys.stdin)['owner_inputs_after_approval'] is None" || fail "derive: owner_inputs $v not null"
  grep -q "is not a count" "$tmp/err" || fail "derive: owner_inputs $v not said"
  grep -q "counted as 0" "$tmp/err" && fail "derive: owner_inputs $v also said 'counted as 0'"
done
sed 's/:00Z"/:00"/g' "$tmp/in.json" > "$tmp/naive.json"
set +e; python3 "$rr" derive "$tmp/naive.json" --track standard --ci-green-at 2026-12-17T14:15:00Z 2>"$tmp/err"; rc=$?; set -e
[ "$rc" = 1 ] && grep -q "no timezone" "$tmp/err" || fail "derive: naive event time not refused"
# calibration: local -> the review outcome comes from the local jsonl
python3 - "$tmp/in3.json" > "$tmp/in6.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
d[0]["comments"].append({"body": "<!-- sdd-kit:event v1 -->\nkit: 0.3.3 · cmd: review · state: in_review · track: standard · proposed: standard · confirmed: standard", "created_at": "2026-12-17T14:00:00Z"})
print(json.dumps(d))
PY
echo '{"card":"pr-9","ts":"2026-12-17T14:00:01Z","outcome":{"review_blocker":0,"owner_inputs":3}}' > "$tmp/local.jsonl"
python3 "$rr" derive "$tmp/in6.json" --track standard --jsonl "$tmp/local.jsonl" 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin)
assert d['owner_inputs_after_approval']==3, d; assert 'sdd-kit:review' in d['skills_used'], d" || fail "derive --jsonl"
# no event at all -> exit 1, never a normal-looking empty result
echo '[{"card":"pr-1","comments":[{"body":"hi","created_at":"2026-12-17T10:00:00Z"}]}]' > "$tmp/none.json"
set +e; python3 "$rr" derive "$tmp/none.json" --track standard 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "derive without events: exit $rc, want 1"
# hours left null, with a note: no classification event; no pr and no green; green before classification
null_hours() { # null_hours <name> <comments> <note> [args]
  f="$2"; note="$3"; shift 3
  python3 "$rr" derive "$f" --track standard "$@" 2>"$tmp/err" | python3 -c "import json,sys; d=json.load(sys.stdin)
assert d['hours_to_draft_pr_green_ci'] is None, d" || fail "derive $1: hours not null"
  grep -q "$note" "$tmp/err" || fail "derive $1: null hours not said"
}
echo '[{"card":"pr-2","comments":[{"body":"<!-- sdd-kit:event v1 -->\nkit: 0.3.3 · cmd: intake · state: captured · track: none · proposed: none · confirmed: none","created_at":"2026-12-17T10:00:00Z"}]}]' > "$tmp/nocls.json"
null_hours "no classification" "$tmp/nocls.json" "no classification event"
echo '[{"card":"pr-3","comments":[{"body":"<!-- sdd-kit:event v1 -->\nkit: 0.3.3 · cmd: flow · state: ready · track: standard · proposed: standard · confirmed: standard","created_at":"2026-12-17T10:00:00Z"}]}]' > "$tmp/nopr.json"
null_hours "no green" "$tmp/nopr.json" "no --ci-green-at"
null_hours "no pr under --no-ci" "$tmp/nopr.json" "no --ci-green-at" --no-ci
null_hours "pr but no green and no --no-ci" "$tmp/in.json" "no --ci-green-at"
null_hours "green before start" "$tmp/nopr.json" "is before start" --ci-green-at 2026-12-17T09:00:00Z
# a usage error is exit 1, never the "line refused" exit 2
set +e; python3 "$rr" append --nope 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "usage error: exit $rc, want 1"
echo "PASS: run-record derive"

# 2. append: a valid line goes in; the file then has exactly that line.
dir="$tmp/metrics"; deny="$tmp/deny.txt"; printf 'acme corp\n\n' > "$deny"
line() { python3 - "$@" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for kv in sys.argv[2:]:
    k, v = kv.split("=", 1)
    d[k] = json.loads(v)
print(json.dumps(d))
PY
}
cp "$root/schema/examples/run.json" "$tmp/ok.json"
python3 "$rr" append "$tmp/ok.json" --dir "$dir" --denylist "$deny" >/dev/null || fail "append of a valid line"
[ "$(wc -l < "$dir/runs.jsonl")" = 1 ] || fail "append wrote $(wc -l < "$dir/runs.jsonl") lines"
cp "$dir/runs.jsonl" "$tmp/before"
echo "PASS: run-record append valid"

# 3. refusals: exit 2 and the file is unchanged.
refused() { # refused <name> <line file>
  set +e; python3 "$rr" append "$2" --dir "$dir" --denylist "$deny" 2>"$tmp/err"; rc=$?; set -e
  [ "$rc" = 2 ] || fail "$1: exit $rc, want 2"
  cmp -s "$dir/runs.jsonl" "$tmp/before" || fail "$1: runs.jsonl changed"
}
echo '[1]' > "$tmp/l7.json"; refused "not an object" "$tmp/l7.json"
line "$tmp/ok.json" 'card="c-dup"' > "$tmp/l0.json"; refused "repeated run_id" "$tmp/l0.json"
grep -q "run_id .* already recorded" "$tmp/err" || fail "repeated run_id: wrong reason"
line "$tmp/ok.json" 'run_id="b"' 'card="c-b"' 'track="sideways"' > "$tmp/l1.json"; refused "schema" "$tmp/l1.json"
line "$tmp/ok.json" 'run_id="c"' 'card="c-c"' 'owner_inputs_after_approval=2' > "$tmp/l2.json"; refused "stops count" "$tmp/l2.json"
line "$tmp/ok.json" 'run_id="d"' 'card="c-d"' 'title="Portal da ACME Corp"' > "$tmp/l3.json"; refused "denylist" "$tmp/l3.json"
line "$tmp/ok.json" 'run_id="2026-12-17-acme-corp"' 'card="c-e"' > "$tmp/l5.json"; refused "denylist in run_id" "$tmp/l5.json"
echo "not json" > "$tmp/l4.json"; refused "not JSON" "$tmp/l4.json"
grep -q "denylisted" "$tmp/err" && fail "not-JSON refusal reported a denylist hit"
line "$tmp/ok.json" 'run_id="f"' > "$tmp/l6.json"; refused "same card" "$tmp/l6.json"
grep -q "card .* already recorded" "$tmp/err" || fail "same card: wrong reason"
# a denylist term matches inside longer words too, as in the gate's grep -F (deliberate)
printf 'art\n' > "$tmp/deny2.txt"
line "$tmp/ok.json" 'run_id="h"' 'card="c-h"' 'title="Partial fix"' > "$tmp/l8.json"
set +e; python3 "$rr" append "$tmp/l8.json" --dir "$dir" --denylist "$tmp/deny2.txt" 2>/dev/null; rc=$?; set -e
[ "$rc" = 2 ] || fail "denylist substring: exit $rc, want 2 (same rule as the gate)"
echo "PASS: run-record refusals (repeated id, same card, schema, stops count, denylist, not JSON)"

# 3b. Environment problems exit 1, not 2; a missing default denylist is said, not silent.
line "$tmp/ok.json" 'run_id="g"' 'card="c-g"' > "$tmp/l7.json"
set +e
python3 "$rr" append "$tmp/l7.json" --dir "$dir" --denylist "$tmp/no-such.txt" 2>/dev/null; rc1=$?
python3 "$rr" append "$tmp/l7.json" --dir "$dir" --denylist "$deny" --schema "$tmp/no-schema.json" 2>/dev/null; rc2=$?
set -e
[ "$rc1" = 1 ] || fail "explicit missing denylist: exit $rc1, want 1"
[ "$rc2" = 1 ] || fail "missing schema: exit $rc2, want 1"
cmp -s "$dir/runs.jsonl" "$tmp/before" || fail "environment failure wrote a line"
env -u SDD_KIT_DENYLIST XDG_CONFIG_HOME="$tmp/xdg" python3 "$rr" append "$tmp/l7.json" --dir "$dir" 2>"$tmp/err" >/dev/null || fail "append without denylist file"
grep -q "not checked" "$tmp/err" || fail "missing default denylist was silent"
# default dir under XDG_CONFIG_HOME; SDD_KIT_DENYLIST naming a missing file -> exit 1; corrupt runs file -> exit 1
line "$tmp/ok.json" 'run_id="i"' 'card="c-i"' > "$tmp/l9.json"
env -u SDD_KIT_METRICS_DIR XDG_CONFIG_HOME="$tmp/xdg2" SDD_KIT_DENYLIST="$deny" python3 "$rr" append "$tmp/l9.json" >/dev/null 2>&1 || fail "append to the default dir"
[ -s "$tmp/xdg2/sdd-kit/metrics/runs.jsonl" ] || fail "default dir is not XDG_CONFIG_HOME/sdd-kit/metrics"
set +e; SDD_KIT_DENYLIST="$tmp/missing.txt" python3 "$rr" append "$tmp/l9.json" --dir "$tmp/m3" 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "SDD_KIT_DENYLIST missing: exit $rc, want 1"
mkdir -p "$tmp/bad"; printf 'garbage\n' > "$tmp/bad/runs.jsonl"; cp "$tmp/bad/runs.jsonl" "$tmp/bad.before"
set +e; python3 "$rr" append "$tmp/l9.json" --dir "$tmp/bad" --denylist "$deny" 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "corrupt runs.jsonl: exit $rc, want 1"
cmp -s "$tmp/bad/runs.jsonl" "$tmp/bad.before" || fail "corrupt runs.jsonl changed"
# a schema check that cannot run (unparseable schema) is exit 1, not a refusal
echo '{' > "$tmp/bad-schema.json"
set +e; python3 "$rr" append "$tmp/l9.json" --dir "$tmp/m4" --denylist "$deny" --schema "$tmp/bad-schema.json" 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "unparseable schema: exit $rc, want 1"
[ -e "$tmp/m4/runs.jsonl" ] && fail "unparseable schema: runs.jsonl written"
# a runs.jsonl whose last line has no newline: the new line still goes on its own line
mkdir -p "$tmp/nonl"; printf '{"run_id":"old","card":"x"}' > "$tmp/nonl/runs.jsonl"
python3 "$rr" append "$tmp/l9.json" --dir "$tmp/nonl" --denylist "$deny" >/dev/null 2>&1 || fail "append after a line without newline"
python3 -c "import json,sys; ls=open(sys.argv[1]).read().splitlines(); assert len(ls)==2 and all(json.loads(l) for l in ls)" "$tmp/nonl/runs.jsonl" \
  || fail "append merged two records on one line"
# uvx missing, or a denylist that is not text: exit 1, nothing written
set +e; env PATH="$tmp/nobin" "$(command -v python3)" "$rr" append "$tmp/l9.json" --dir "$tmp/m5" --denylist "$deny" 2>"$tmp/err"; rc=$?; set -e
[ "$rc" = 1 ] && grep -q "uvx not found" "$tmp/err" || fail "uvx missing: exit $rc, want 1 with the reason"
printf '\xff\xfe\n' > "$tmp/deny-bin.txt"
set +e; python3 "$rr" append "$tmp/l9.json" --dir "$tmp/m5" --denylist "$tmp/deny-bin.txt" 2>"$tmp/err"; rc=$?; set -e
[ "$rc" = 1 ] && grep -q "is not readable" "$tmp/err" || fail "unreadable denylist: exit $rc, want 1 with the reason"
[ -e "$tmp/m5/runs.jsonl" ] && fail "environment failure wrote runs.jsonl"
# a runs.jsonl line that is JSON but not an object is corrupt too
mkdir -p "$tmp/bad2"; printf '[1]\n' > "$tmp/bad2/runs.jsonl"
set +e; python3 "$rr" append "$tmp/l9.json" --dir "$tmp/bad2" --denylist "$deny" 2>"$tmp/err"; rc=$?; set -e
[ "$rc" = 1 ] || fail "non-object runs.jsonl line: exit $rc, want 1"
grep -q "line 1 is not a JSON object" "$tmp/err" || fail "non-object runs.jsonl line: reason not said"
echo "PASS: run-record environment (exit 1, default dir, denylist absence said)"

# 4. STAGES stays in step with reference/tracks.md: every stage it names appears in that track's row.
python3 - "$rr" "$root/plugins/sdd-kit/reference/tracks.md" <<'PY' || fail "STAGES drifted from tracks.md"
import importlib.util, re, sys
spec = importlib.util.spec_from_file_location("rr", sys.argv[1]); m = importlib.util.module_from_spec(spec)
sys.path.insert(0, sys.argv[1].rsplit("/", 1)[0]); spec.loader.exec_module(m)
rows = {r.group(1): r.group(2) for r in re.finditer(r"^\| `(\w+)` \|[^|]*\|[^|]*\|[^|]*\| (.+?) \|$", open(sys.argv[2]).read(), re.M)}
for track, stages in m.STAGES.items():
    for s in stages[1:]:  # flow classifies every track; the rows list the stages after it
        assert s in rows[track], (track, s)
# and back: the row's stages up to the record point (qa only applies with UI) are all in STAGES
for track, last in (("trivial", "pr"), ("fix", "review"), ("standard", "review")):
    row = [re.match(r"\s*([a-z-]+)", part).group(1) for part in rows[track].split("->")]
    row = [s for s in row[: row.index(last) + 1] if s != "qa"]
    assert row == m.STAGES[track][1:], (track, row, m.STAGES[track])
PY
echo "PASS: run-record stages match tracks.md"

# 5. The schema requires exactly the 11 fields agreed for the run line.
python3 - "$root/schema/run.schema.json" <<'PY' || fail "run.schema.json required list drifted from the 11 agreed fields"
import json, sys
want = {"run_id", "date", "title", "track", "owner_inputs_after_approval", "stops", "spec_rounds",
        "review_findings_per_commit", "skills_used", "skills_skipped", "hours_to_draft_pr_green_ci"}
assert set(json.load(open(sys.argv[1]))["required"]) == want
PY
echo "PASS: run-record schema requires the 11 fields"
