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
out="$(python3 "$rr" derive "$tmp/in.json" --track standard)"
echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin)
assert d['skills_used']==['sdd-kit:flow','sdd-kit:groom','sdd-kit:build','sdd-kit:pr','sdd-kit:review'], d
assert d['skills_skipped']==['sdd-kit:design'], d
assert d['hours_to_draft_pr_green_ci']==3.5, d
assert d['owner_inputs_after_approval']==2, d" || fail "derive: $out"
out="$(python3 "$rr" derive "$tmp/in.json" --track standard --ci-green-at 2026-12-17T14:15:00Z)"
echo "$out" | python3 -c "import json,sys; assert json.load(sys.stdin)['hours_to_draft_pr_green_ci']==4.25" \
  || fail "derive --ci-green-at: $out"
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
refused "repeated run_id" "$tmp/ok.json"
line "$tmp/ok.json" 'run_id="b"' 'track="sideways"' > "$tmp/l1.json"; refused "schema" "$tmp/l1.json"
line "$tmp/ok.json" 'run_id="c"' 'owner_inputs_after_approval=2' > "$tmp/l2.json"; refused "stops count" "$tmp/l2.json"
line "$tmp/ok.json" 'run_id="d"' 'title="Portal da ACME Corp"' > "$tmp/l3.json"; refused "denylist" "$tmp/l3.json"
line "$tmp/ok.json" 'run_id="2026-12-17-acme-corp"' > "$tmp/l5.json"; refused "denylist in run_id" "$tmp/l5.json"
echo "not json" > "$tmp/l4.json"; refused "not JSON" "$tmp/l4.json"
grep -q "denylisted" "$tmp/err" && fail "not-JSON refusal reported a denylist hit"
echo "PASS: run-record refusals (repeated id, schema, stops count, denylist, not JSON)"

# 4. STAGES stays in step with reference/tracks.md: every stage it names appears in that track's row.
python3 - "$rr" "$root/plugins/sdd-kit/reference/tracks.md" <<'PY' || fail "STAGES drifted from tracks.md"
import importlib.util, re, sys
spec = importlib.util.spec_from_file_location("rr", sys.argv[1]); m = importlib.util.module_from_spec(spec)
sys.path.insert(0, sys.argv[1].rsplit("/", 1)[0]); spec.loader.exec_module(m)
rows = {r.group(1): r.group(2) for r in re.finditer(r"^\| `(\w+)` \|[^|]*\|[^|]*\|[^|]*\| (.+?) \|$", open(sys.argv[2]).read(), re.M)}
for track, stages in m.STAGES.items():
    for s in stages[1:]:  # flow classifies every track; the rows list the stages after it
        assert s in rows[track], (track, s)
PY
echo "PASS: run-record stages match tracks.md"
