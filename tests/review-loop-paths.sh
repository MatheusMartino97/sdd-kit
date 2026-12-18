#!/usr/bin/env bash
# Regression cases for the review loop added after the acceptance tests were locked: loop-add --line-file,
# loop-add sequence checks, loop-decide on a missing history, decide/check-line refusals, churn on a refuted
# finding, and plan-check's deferred-line edge cases. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rl="$root/plugins/sdd-kit/scripts/review-loop.py"
rs="$root/plugins/sdd-kit/scripts/run-state.sh"
pc="$root/plugins/sdd-kit/scripts/plan-check.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: review-loop-paths: $1"; exit 1; }
L() { printf '{"rodada": %s, "origem": "%s", "revisor": "%s", "revisor_status": "%s", "id": %s, "severidade": %s, "estado": %s, "sobre_correcao": %s}\n' "$@"; }
clean() { L "$1" revisor "$2" ran null null null null; }
find_() { L "$1" revisor "$2" ran "\"$3\"" "\"$4\"" '"aberto"' false; }
route() { L "$1" roteamento "$2" ran "\"$3\"" "\"$4\"" "\"$5\"" "$6"; }
exit2() { # exit2 <label> <cmd...>
  local code=0; "${@:2}" >/dev/null 2>&1 || code=$?; [ "$code" = 2 ] || fail "$1: expected exit 2, got $code"; }

# ---- review-loop.py refusals
route 1 A x minor resolvido false > "$tmp/h1.jsonl"; route 2 A x minor resolvido false >> "$tmp/h1.jsonl"
exit2 "decide on rounds with no reviewer line" python3 "$rl" decide "$tmp/h1.jsonl" --cap 3 --limpas 2
exit2 "check-line with an extra key" python3 "$rl" check-line "$(clean 1 A | sed 's/}$/, "extra": 1}/')"
exit2 "revisor line marked resolvido" python3 "$rl" check-line "$(L 1 revisor A ran '"x"' '"major"' '"resolvido"' false)"
exit2 "revisor line with sobre_correcao true" python3 "$rl" check-line "$(L 1 revisor A ran '"x"' '"major"' '"aberto"' true)"
exit2 "not_run line with a finding id" python3 "$rl" check-line "$(L 1 revisor A not_run '"x"' '"major"' '"aberto"' false)"
for bad in '"rodada": "1"' '"rodada": true' '"rodada": 0'; do
  exit2 "check-line with $bad" python3 "$rl" check-line "$(clean 1 A | sed "s/\"rodada\": 1/$bad/")"
done
exit2 "check-line with an empty revisor" python3 "$rl" check-line "$(clean 1 '')"
exit2 "check-line with an empty id" python3 "$rl" check-line "$(L 1 revisor A ran '""' '"major"' '"aberto"' false)"
exit2 "check-line with a duplicate key" python3 "$rl" check-line "$(find_ 1 A x major | sed 's/}$/, "severidade": "minor"}/')"
exit2 "check-line with deep nesting" python3 "$rl" check-line "$(python3 -c 'print("["*5000 + "]"*5000)')"
exit2 "decide with a non-integer --cap" python3 "$rl" decide "$tmp/h1.jsonl" --cap abc --limpas 2
exit2 "decide with --cap twice" python3 "$rl" decide "$tmp/h1.jsonl" --cap 3 --cap 3 --limpas 2
exit2 "check-line with id null on a routing line" python3 "$rl" check-line "$(L 1 roteamento A ran null null null null)"
{ find_ 1 A f1 major; route 1 A f1 major corrigido false; find_ 2 A f2 major; route 2 A f2 major resolvido true
  find_ 2 A f3 major; route 2 A f3 major corrigido false; } > "$tmp/h2.jsonl"
[ "$(python3 "$rl" decide "$tmp/h2.jsonl" --cap 3 --limpas 2)" = continua ] || fail "a refuted finding flagged sobre_correcao must not be churn"

{ find_ 1 A f1 major; route 1 A f1 major corrigido false; find_ 2 A f1 major; route 2 A f1 major resolvido false; } > "$tmp/h3.jsonl"
[ "$(python3 "$rl" decide "$tmp/h3.jsonl" --cap 3 --limpas 2)" = continua ] || fail "a later resolvido must not clean an earlier round"

{ L 1 revisor A ran null null null null; L 2 revisor A ran '"y"' '"minor"' '"aberto"' false; route 2 A y major corrigido true; } > "$tmp/h5.jsonl"
[ "$(python3 "$rl" decide "$tmp/h5.jsonl" --cap 3 --limpas 2)" = convergiu ] || fail "convergiu is checked before churn"

{ clean 1 A; find_ 2 A f1 major; route 2 A f1 major corrigido false; clean 3 A; } > "$tmp/h6.jsonl"
[ "$(python3 "$rl" decide "$tmp/h6.jsonl" --cap 3 --limpas 2)" = continua ] || fail "clean rounds must be consecutive (clean, dirty, clean is not convergiu)"
{ clean 1 A; clean 2 A; clean 1 A; } > "$tmp/h7.jsonl"
exit2 "decide on a rodada going back" python3 "$rl" decide "$tmp/h7.jsonl" --cap 3 --limpas 2

# ---- run-state.sh loop-* wrappers
git init -q "$tmp/repo"; cd "$tmp/repo"
hist="$(bash "$rs" dir PR-9)/review-loop/review.jsonl"
L 1 revisor A ran "\"a'\$(touch $tmp/pwned)'.py:r:k\"" '"major"' '"aberto"' false > "$tmp/l1.json"
bash "$rs" loop-add PR-9 review --line-file "$tmp/l1.json" || fail "loop-add --line-file of a valid line must exit 0"
[ ! -e "$tmp/pwned" ] || fail "loop-add --line-file must not run anything in the line"
[ "$(wc -l < "$hist")" = 1 ] || fail "loop-add --line-file must append the line"
[ "$(bash "$rs" loop-next PR-9 review)" = 2 ] || fail "loop-next after a --line-file round 1 must print 2"
echo '{"rodada": 1}' > "$tmp/bad.json"
exit2 "loop-add --line-file of an invalid line" bash "$rs" loop-add PR-9 review --line-file "$tmp/bad.json"
exit2 "loop-add --line-file of a missing file" bash "$rs" loop-add PR-9 review --line-file "$tmp/none.json"
exit2 "loop-add skipping a round" bash "$rs" loop-add PR-9 review "$(clean 3 A)"
exit2 "loop-add opening a round with a routing line" bash "$rs" loop-add PR-9 review "$(route 2 A f1 major corrigido false)"
[ "$(wc -l < "$hist")" = 1 ] || fail "refused loop-add lines must not be written"
bash "$rs" loop-add PR-9 review "$(route 1 A "a'\$(touch $tmp/pwned)'.py:r:k" major corrigido false)" || fail "a routing line of the current round must be accepted"
bash "$rs" loop-add PR-9 review "$(clean 2 A)" || fail "the next round must be accepted"
L 2 revisor A ran '"x\u2028y.py:r:k"' '"minor"' '"aberto"' false > "$tmp/sep.json"
bash "$rs" loop-add PR-9 review --line-file "$tmp/sep.json" || fail "loop-add of an id with U+2028 must exit 0"
[ "$(bash "$rs" loop-next PR-9 review)" = 3 ] || fail "a line with U+2028 in a string must read back as one line"
exit2 "loop-add --line-file without a path" bash "$rs" loop-add PR-9 review --line-file
exit2 "loop-add of a rodada going back" bash "$rs" loop-add PR-9 review "$(clean 1 A)"
exit2 "loop-decide on a missing history" bash "$rs" loop-decide PR-9 other --cap 3 --limpas 2
exit2 "loop-decide with a stray argument" bash "$rs" loop-decide PR-9 review extra --cap 3 --limpas 2
{ L 2 revisor A ran '"x"' '"minor"' '"aberto"' false; L 2 revisor A ran '"y"' '"minor"' '"aberto"' false; } > "$tmp/two.json"
exit2 "loop-add --line-file with two lines" bash "$rs" loop-add PR-9 review --line-file "$tmp/two.json"
for k in 1 2; do                                            # two archives of one loop never overwrite each other
  bash "$rs" loop-add PR-9 twice "$(clean 1 A)"; bash "$rs" loop-add PR-9 twice "$(clean 2 A)"
  [ "$(bash "$rs" loop-decide PR-9 twice --cap 3 --limpas 2)" = convergiu ] || fail "twice: expected convergiu"
done
[ "$(ls "$(dirname "$hist")"/twice.*.jsonl | wc -l)" = 2 ] || fail "two archives of the same loop must both be kept"

# ---- plan-check deferred-line edge cases
cat > "$tmp/card.md" <<'EOF'
## Problema
Exportação ignora o filtro.
## Critérios de aceite
- [ ] Quando o filtro está ativo, a exportação deve conter só as linhas filtradas · prova: tests/export.test.ts::exports only filtered rows
## Como verificar
```done_when
npm test -- export
```
EOF
plan() { # plan <testes de aceite tail> <done_when command>
  cat > "$tmp/plan.md" <<EOF
<!-- sdd-kit:plan v1 -->
## Objetivo
Exportar só as linhas filtradas.
## Arquivos que mudam
- tests/export.test.ts · Criar · teste de aceite
## Passos
1. Escrever o teste de aceite · critérios: 1 · arquivos: tests/export.test.ts
## Testes novos
- tests/export.test.ts · exports only filtered rows · prova o critério 1 · falha hoje porque exporta tudo
## Testes de aceite
- tests/export.test.ts · exports only filtered rows · critérios: 1 · $1
## Riscos
- nenhum
## Como verificar
\`\`\`done_when
$2
\`\`\`
<!-- /sdd-kit:plan -->
EOF
}
gap() { # gap <label> <text>
  local out code=0; out=$(python3 "$pc" "$tmp/card.md" "$tmp/plan.md") || code=$?
  [ "$code" = 1 ] && grep -qF "$2" <<<"$out" || { echo "$out"; fail "$1: expected a gap with '$2'"; }; }
plan "sha256: 0123456789ab · após a review: qa" "npm test -- export"; gap "both sha256 and após a review" "pick one"
plan "sha256: pendente" "npm test -- export"; sed -i 's#exports only filtered rows · critérios#linha \`após a review:\` no nome · critérios#' "$tmp/plan.md"
out=$(python3 "$pc" "$tmp/card.md" "$tmp/plan.md") || { echo "$out"; fail "a test name mentioning após a review: is not a deferred line"; }
for cmd in "bash ./tests/export.test.ts" "bash tests/export.test.ts;" "bash 'tests/export.test.ts'"; do
  plan "após a review: ship" "$cmd"; gap "deferred test in done_when as: $cmd" "is in done_when"
done

plan "após a review: qa" "bash tests/export.test.ts"; sed -i 's#^- tests/export.test.ts · exports only filtered rows · critérios#- ./tests/export.test.ts · exports only filtered rows · critérios#' "$tmp/plan.md"
gap "plan line written with ./" "is in done_when"

# ---- skill text: each loop calls decide, and a deferred criterion never blocks build or verification
sk="$root/plugins/sdd-kit/skills"
for pair in "build|loop-decide <card> build-passo-<n>" "build|Loop \`seguranca\`" "build|only proof is a deferred line (\`após a review: <stage>\`) is skipped here" \
  "review|\`review-leve\` (light mode)" "verification-before-completion|the mark \`prova pendente · <etapa>\` until that stage runs it"; do
  grep -qF "${pair#*|}" "$sk/${pair%%|*}/SKILL.md" || fail "${pair%%|*}/SKILL.md lost: ${pair#*|}"
done

# ---- version: the sdd-kit-design entry stays out of the 0.6.0 bump
python3 - "$root/.claude-plugin/marketplace.json" <<'PY' || fail "sdd-kit-design must stay 0.5.0"
import json, sys
p = {x["name"]: x for x in json.load(open(sys.argv[1]))["plugins"]}
sys.exit(0 if p["sdd-kit-design"].get("version") == "0.5.0" else 1)
PY

echo "PASS: review-loop-paths"
