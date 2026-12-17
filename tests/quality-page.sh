#!/usr/bin/env bash
# quality-page.py: self-contained page with the inputs chart and every other metric of runs.jsonl.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
qp="$root/plugins/sdd-kit/scripts/quality-page.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
has() { grep -qF -- "$2" "$tmp/out.html" || fail "$1: missing $2"; }

# 1. Two runs: every run id, the inputs value of each, the target, each metric section, no external URL.
python3 - "$root/schema/examples/run.json" > "$tmp/runs.jsonl" <<'PY'
import json, sys
a = json.load(open(sys.argv[1]))
b = dict(a, run_id="2026-12-18-segunda", date="2026-12-18", title="Segunda <rodada>",
         owner_inputs_after_approval=0, stops=[], spec_rounds=1, review_findings_per_commit=[3],
         skills_skipped=["sdd-kit:design"], hours_to_draft_pr_green_ci=None)
print(json.dumps(a)); print("not json"); print(json.dumps(b)); print("[1]")
PY
python3 "$qp" "$tmp/runs.jsonl" -o "$tmp/out.html" 2>"$tmp/err"
grep -q "line 2 is not JSON" "$tmp/err" || fail "bad line not reported"
grep -q "line 4 is not an object; skipped" "$tmp/err" || fail "non-object line not reported"
[ "$(grep -o 'class="zero"' "$tmp/out.html" | wc -l)" = 1 ] || fail "a run with 0 inputs is not drawn as the target mark"
has "skipped cell" "<td>sdd-kit:design</td>"
has "doctype" "<!DOCTYPE html>"
has "run 1" "2026-12-17-exemplo"; has "run 2" "2026-12-18-segunda"
has "headline" "0 input(s) do dono depois da aprovação na última rodada. Meta: 0"
has "target" "meta: 0"
has "inputs of run 1" "Exemplo de rodada · 2026-12-17 · 1 input(s)"
has "stops" "fato do código não conferido"; has "avoidable" "evitável na spec"
has "spec rounds" "Rodadas da spec: mediana 2"
has "findings" "3 commit(s) revisado(s), 5 achado(s)"
has "skipped" "Etapas puladas em alguma rodada: sdd-kit:design"
has "hours" "<td>2.5</td>"; has "skills used" "sdd-kit:review"
has "escaped title" "Segunda &lt;rodada&gt;"
grep -q "<rodada>" "$tmp/out.html" && fail "title not escaped"
grep -qiE "(src|href)=[\"']?(https?:)?//|url\(|@import|<script|<link" "$tmp/out.html" && fail "external resource or script in the page"
has "bar height of the top run" "height:100.0%"
has "median hours figure" "<b>2.5</b>horas"
echo "PASS: quality-page with runs"

# 1b. Stops split by cause: avoidable in the spec on one row, not avoidable on another.
python3 - "$root/schema/examples/run.json" > "$tmp/split.jsonl" <<'PY'
import json, sys
a = json.load(open(sys.argv[1]))
print(json.dumps(dict(a, owner_inputs_after_approval=2, stops=[
    {"cause": "fact_not_checked", "avoidable_in_spec": True},
    {"cause": "authorization", "avoidable_in_spec": False}])))
PY
python3 "$qp" "$tmp/split.jsonl" -o "$tmp/split.html"
python3 - "$tmp/split.html" <<'PY' || fail "stops split: avoidable and not avoidable on the wrong rows"
import re, sys
h = open(sys.argv[1]).read()
row = lambda label: re.search(r'<div class="row"><span>' + label + r'</span>(.*?)</div><span>', h).group(1)
fact, auth = row("fato do código não conferido"), row("autorização")
assert 'class="a"' in fact and 'title="evitável na spec: 1"' in fact and 'class="n"' not in fact, fact
assert 'class="n"' in auth and 'title="não evitável: 1"' in auth and 'class="a"' not in auth, auth
assert "<b>1 de 2</b>paradas evitáveis na spec" in h
PY
echo "PASS: quality-page stops split (avoidable or not)"

# 2. A missing file is an error (a wrong path must not republish an empty page); an empty one says so.
set +e; python3 "$qp" "$tmp/none.jsonl" -o "$tmp/none.html" 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || fail "missing runs file: exit $rc, want 1"
[ -e "$tmp/none.html" ] && fail "missing runs file still wrote a page"
: > "$tmp/empty.jsonl"; python3 "$qp" "$tmp/empty.jsonl" -o "$tmp/out.html"
has "empty file" "Nenhuma rodada registrada ainda"
echo "PASS: quality-page empty"

# 3. Every stop cause of the schema has a label on the page, and no label is for an unknown cause.
python3 - "$qp" "$root/schema/run.schema.json" <<'PY' || fail "CAUSES drifted from the schema enum"
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("qp", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
enum = json.load(open(sys.argv[2]))["properties"]["stops"]["items"]["properties"]["cause"]["enum"]
assert sorted(m.CAUSES) == sorted(enum), (sorted(m.CAUSES), sorted(enum))
PY
echo "PASS: quality-page causes match the schema"

# 4. A line without owner_inputs: noted, drawn as "no data", left out of the median; section headings present.
python3 - "$root/schema/examples/run.json" > "$tmp/gap.jsonl" <<'PY'
import json, sys
a = json.load(open(sys.argv[1])); b = dict(a, run_id="sem-dado"); b.pop("owner_inputs_after_approval"); b.pop("spec_rounds")
print(json.dumps(b))
PY
python3 "$qp" "$tmp/gap.jsonl" -o "$tmp/out.html" 2>"$tmp/err"
grep -q "has no owner_inputs_after_approval" "$tmp/err" || fail "missing owner_inputs not noted"
grep -q "has no spec_rounds" "$tmp/err" || fail "missing spec_rounds not noted"
grep -q "lacks owner_inputs_after_approval, spec_rounds" "$tmp/err" || fail "missing keys not listed"
has "rounds median without data" "Rodadas da spec: mediana —"
has "no-data mark" 'class="none"'; has "median without data" "<b>—</b>mediana de inputs"
grep -q 'class="zero"' "$tmp/out.html" && fail "missing owner_inputs drawn as the target 0"
python3 "$qp" "$tmp/runs.jsonl" -o "$tmp/out.html" 2>/dev/null
for h in "Inputs do dono depois da aprovação, por rodada" "Paradas por causa" "Spec, review e skills" "Todas as rodadas"; do has "heading" "<h2>$h</h2>"; done
# 5. A hand-edited line with malformed values is drawn with a note, never a crash.
python3 - "$root/schema/examples/run.json" > "$tmp/bad.jsonl" <<'PY'
import json, sys
a = json.load(open(sys.argv[1]))
print(json.dumps(dict(a, title=5, owner_inputs_after_approval=2, stops=[{"avoidable_in_spec": True}, "x"],
                      hours_to_draft_pr_green_ci="2", review_findings_per_commit=["1", 2])))
PY
python3 "$qp" "$tmp/bad.jsonl" -o "$tmp/out.html" 2>"$tmp/err" || fail "malformed line crashed the page"
grep -q "a stop that is not an object with a cause" "$tmp/err" || fail "malformed stop not noted"
grep -q "hours that are not a number" "$tmp/err" || fail "malformed hours not noted"
has "other cause row" "<span>outra</span>"
grep -q ">None<\|None (evit" "$tmp/out.html" && fail "a stop without cause shows None"
echo "PASS: quality-page missing inputs and headings"
