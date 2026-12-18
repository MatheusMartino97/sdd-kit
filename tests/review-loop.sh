#!/usr/bin/env bash
# review-loop.py decide: one word per history (convergiu, churn, teto, continua) by the first rule that holds,
# exit 2 on invalid input; run-state.sh loop-add / loop-next / loop-decide wrap it under the card's run dir. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rl="$root/plugins/sdd-kit/scripts/review-loop.py"
rs="$root/plugins/sdd-kit/scripts/run-state.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: review-loop: $1"; exit 1; }

# L <rodada> <origem> <revisor> <status> <id|null> <severidade|null> <estado|null> <sobre_correcao|null>
L() { printf '{"rodada": %s, "origem": "%s", "revisor": "%s", "revisor_status": "%s", "id": %s, "severidade": %s, "estado": %s, "sobre_correcao": %s}\n' "$@"; }
clean() { L "$1" revisor "$2" ran null null null null; }                       # reviewer ran, found nothing
find_() { L "$1" revisor "$2" ran "\"$3\"" "\"$4\"" '"aberto"' false; }       # reviewer finding
route() { L "$1" roteamento "$2" ran "\"$3\"" "\"$4\"" "\"$5\"" "$6"; }        # routing line
n=0
expect() { # expect <word> <file> <cap> <limpas> [estagnacao]
  local out code=0; n=$((n + 1))
  out=$(python3 "$rl" decide "$2" --cap "$3" --limpas "$4" ${5:+--estagnacao "$5"} 2>&1) || code=$?
  [ "$code" = 0 ] && [ "$out" = "$1" ] || fail "case $n ($2): expected '$1' exit 0, got '$out' exit $code"
}
invalid() { # invalid <label> <args...>
  local code=0 err; n=$((n + 1))
  err=$(python3 "$rl" "${@:2}" 2>&1 >/dev/null) || code=$?
  [ "$code" = 2 ] && grep -q '^review-loop: ' <<<"$err" || fail "case $n ($1): expected exit 2 and 'review-loop: <problem>', got $code: $err"
}
f() { cat > "$tmp/$1.jsonl"; echo "$tmp/$1.jsonl"; }

# ---- one case per rule
h=$(f open <<EOF
$(find_ 1 A f1 major)
$(clean 1 B)
$(route 1 A f1 major corrigido false)
EOF
); expect continua "$h" 3 2
h=$(f clean1 <<EOF
$(clean 1 A)
$(clean 1 B)
EOF
); expect convergiu "$h" 3 1
expect continua "$h" 3 2                                   # one clean round is not two
h=$(f clean2 <<EOF
$(find_ 1 A f1 major)
$(clean 1 B)
$(route 1 A f1 major corrigido false)
$(clean 2 A)
$(clean 2 B)
$(clean 3 A)
$(find_ 3 B m1 minor)
EOF
); expect convergiu "$h" 3 2                               # a minor never dirties a round
h=$(f churn <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major corrigido false)
$(find_ 2 A f2 blocker)
$(route 2 A f2 blocker corrigido true)
EOF
); expect churn "$h" 3 2
h=$(f notnew <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major corrigido false)
$(find_ 2 A f1 major)
$(route 2 A f1 major corrigido true)
EOF
); expect continua "$h" 3 2                                # churn needs a new finding
h=$(f routesev <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major corrigido false)
$(find_ 2 A f2 major)
$(route 2 A f2 minor corrigido true)
EOF
); expect continua "$h" 3 2                                # churn reads the routing line's severity
h=$(f minorchurn <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major corrigido false)
$(find_ 2 A m2 minor)
$(route 2 A m2 minor corrigido true)
EOF
); expect continua "$h" 3 2                                # churn needs blocker or major
{ for r in 1 2 3 4; do find_ $r A "f$r" major; route $r A "f$r" major corrigido false; done; } > "$tmp/cap.jsonl"
expect teto "$tmp/cap.jsonl" 3 2
expect continua "$tmp/cap.jsonl" 4 2

# ---- estagnou (only with --estagnacao): none of the last n rounds beat the best serious count before them
stag() { local r=1 k c; for c in "$@"; do for k in $(seq 1 "$c"); do find_ $r A "r$r-$k" major; route $r A "r$r-$k" major corrigido false; done
  [ "$c" = 0 ] && clean $r A; r=$((r + 1)); done; }
stag 6 7 6 6 > "$tmp/stag.jsonl"
expect estagnou "$tmp/stag.jsonl" 9 2 3
expect continua "$tmp/stag.jsonl" 9 2                      # without the flag the rule is off
stag 8 7 6 6 > "$tmp/drop.jsonl"; expect continua "$tmp/drop.jsonl" 9 2 3   # it dropped in the window
stag 6 6 6 > "$tmp/short.jsonl"; expect continua "$tmp/short.jsonl" 9 2 3   # needs n+1 rounds
stag 6 7 6 6 > "$tmp/stagcap.jsonl"; expect estagnou "$tmp/stagcap.jsonl" 3 2 3   # estagnou beats teto
stag 2 0 > "$tmp/stagclean.jsonl"; expect convergiu "$tmp/stagclean.jsonl" 9 1 3
invalid "--estagnacao 0" decide "$tmp/stag.jsonl" --cap 3 --limpas 2 --estagnacao 0

# ---- order between rules
h=$(f convcap <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major corrigido false)
$(find_ 2 A f2 major)
$(route 2 A f2 major corrigido false)
$(clean 3 A)
$(clean 4 A)
EOF
); expect convergiu "$h" 3 2                               # convergiu beats teto
h=$(f convchurn <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major corrigido false)
$(find_ 2 A f2 major)
$(route 2 A f2 major resolvido true)
EOF
); expect convergiu "$h" 3 1                               # V refuted f2: round 2 clean; convergiu beats churn
{ for r in 1 2 3; do find_ $r A "f$r" major; route $r A "f$r" major corrigido false; done
  find_ 4 A f4 major; route 4 A f4 major corrigido true; } > "$tmp/churncap.jsonl"
expect churn "$tmp/churncap.jsonl" 3 2                    # churn beats teto

# ---- resolved findings, reviewers that did not run
h=$(f resolved <<EOF
$(find_ 1 A f1 major)
$(route 1 A f1 major resolvido false)
$(find_ 2 A f1 major)
EOF
); expect convergiu "$h" 3 2                               # f1 resolved in round 1 does not dirty round 1 nor 2
h=$(f notrun <<EOF
$(clean 1 A)
$(L 1 revisor B not_run null null null null)
EOF
); expect continua "$h" 3 1
h=$(f missing <<EOF
$(clean 1 A)
$(clean 1 B)
$(clean 2 A)
EOF
); expect continua "$h" 3 2                                # B of round 1 has no line in round 2
printf '%s\n' "$(clean 2 B)" >> "$h"; expect convergiu "$h" 3 2
h=$(f cap0 <<EOF
$(find_ 1 A f1 major)
EOF
); expect teto "$h" 0 2

# ---- empty and missing history
: > "$tmp/empty.jsonl"; expect continua "$tmp/empty.jsonl" 3 2
expect continua "$tmp/does-not-exist.jsonl" 3 2

# ---- invalid input -> exit 2
ok="$tmp/clean1.jsonl"
printf 'not json\n' > "$tmp/i1.jsonl"; invalid "not JSON" decide "$tmp/i1.jsonl" --cap 3 --limpas 2
printf '{"rodada": 1, "origem": "revisor"}\n' > "$tmp/i2.jsonl"; invalid "missing key" decide "$tmp/i2.jsonl" --cap 3 --limpas 2
L 1 revisor A ran '"x"' '"high"' '"aberto"' false > "$tmp/i3.jsonl"; invalid "severity out of list" decide "$tmp/i3.jsonl" --cap 3 --limpas 2
L 1 revisor A ran '"x"' '"major"' '"aberto"' '"yes"' > "$tmp/i4.jsonl"; invalid "sobre_correcao not bool" decide "$tmp/i4.jsonl" --cap 3 --limpas 2
L 1 auditor A ran null null null null > "$tmp/i5.jsonl"; invalid "origem out of list" decide "$tmp/i5.jsonl" --cap 3 --limpas 2
L 1 revisor A ran '"x"' '"major"' '"feito"' false > "$tmp/i11.jsonl"; invalid "estado out of list" decide "$tmp/i11.jsonl" --cap 3 --limpas 2
L 1 revisor A maybe null null null null > "$tmp/i6.jsonl"; invalid "status out of list" decide "$tmp/i6.jsonl" --cap 3 --limpas 2
L 1 revisor A ran '"x"' null '"aberto"' false > "$tmp/i7.jsonl"; invalid "null outside the id:null line" decide "$tmp/i7.jsonl" --cap 3 --limpas 2
L 1 revisor A ran null '"major"' null null > "$tmp/i8.jsonl"; invalid "value on the id:null line" decide "$tmp/i8.jsonl" --cap 3 --limpas 2
clean 2 A > "$tmp/i9.jsonl"; invalid "rodada starts at 2" decide "$tmp/i9.jsonl" --cap 3 --limpas 2
{ clean 1 A; clean 3 A; } > "$tmp/i10.jsonl"; invalid "rodada skips" decide "$tmp/i10.jsonl" --cap 3 --limpas 2
invalid "--limpas 3" decide "$ok" --cap 3 --limpas 3
invalid "--limpas 0" decide "$ok" --cap 3 --limpas 0
invalid "--limpas missing" decide "$ok" --cap 3
invalid "--cap missing" decide "$ok" --limpas 2
invalid "--cap negative" decide "$ok" --cap -1 --limpas 2
invalid "extra argument" decide "$ok" extra --cap 3 --limpas 2
invalid "unknown subcommand" judge "$ok" --cap 3 --limpas 2
python3 "$rl" check-line "$(clean 1 A)" >/dev/null || fail "check-line: a valid line must exit 0"
invalid "check-line invalid" check-line '{"rodada": 1}'

# ---- run-state.sh wrappers, no run.json needed
git init -q "$tmp/repo"; cd "$tmp/repo"
[ "$(bash "$rs" loop-next PR-7 review)" = 1 ] || fail "loop-next without a history must print 1"
bash "$rs" loop-add PR-7 review "$(find_ 1 A f1 major)" || fail "loop-add of a valid line must exit 0"
code=0; bash "$rs" loop-add PR-7 review '{"rodada": 1}' 2>/dev/null || code=$?
[ "$code" = 2 ] || fail "loop-add of an invalid line must exit 2, got $code"
hist="$(bash "$rs" dir PR-7)/review-loop/review.jsonl"
[ "$(wc -l < "$hist")" = 1 ] || fail "loop-add must not write an invalid line"
[ "$(bash "$rs" loop-next PR-7 review)" = 2 ] || fail "loop-next after round 1 must print 2"
[ "$(bash "$rs" loop-decide PR-7 review --cap 3 --limpas 2)" = continua ] || fail "loop-decide must pass the word through"
[ -f "$hist" ] || fail "loop-decide must not archive on continua"
bash "$rs" loop-add PR-7 review "$(route 1 A f1 major corrigido false)"
bash "$rs" loop-add PR-7 review "$(clean 2 A)"
bash "$rs" loop-add PR-7 review "$(clean 3 A)"
[ "$(bash "$rs" loop-decide PR-7 review --cap 3 --limpas 2)" = convergiu ] || fail "loop-decide must print convergiu"
[ ! -f "$hist" ] || fail "loop-decide must archive the history on convergiu"
ls "$(dirname "$hist")"/review.*.jsonl >/dev/null 2>&1 || fail "the archived history must be kept"
[ "$(bash "$rs" loop-next PR-7 review)" = 1 ] || fail "after an archive the next loop starts at round 1"
bash "$rs" loop-add PR-7 loop-estagnou "$(find_ 1 A f1 major)"
bash "$rs" loop-add PR-7 loop-estagnou "$(find_ 2 A f2 major)"
[ "$(bash "$rs" loop-decide PR-7 loop-estagnou --cap 3 --limpas 2 --estagnacao 1)" = estagnou ] || fail "loop-decide must pass --estagnacao"
[ "$(bash "$rs" loop-next PR-7 loop-estagnou)" = 1 ] || fail "loop-decide must archive the history on estagnou"
for w in churn teto; do                                     # churn and teto also end the loop
  bash "$rs" loop-add PR-7 "loop-$w" "$(find_ 1 A f1 major)"
  bash "$rs" loop-add PR-7 "loop-$w" "$(route 1 A f1 major corrigido false)"
  bash "$rs" loop-add PR-7 "loop-$w" "$(find_ 2 A f2 major)"
  bash "$rs" loop-add PR-7 "loop-$w" "$(route 2 A f2 major corrigido "$([ $w = churn ] && echo true || echo false)")"
  [ "$(bash "$rs" loop-decide PR-7 "loop-$w" --cap 1 --limpas 2)" = "$w" ] || fail "loop-decide must print $w"
  [ "$(bash "$rs" loop-next PR-7 "loop-$w")" = 1 ] || fail "loop-decide must archive the history on $w"
done
code=0; bash "$rs" loop-decide PR-7 review --cap 3 --limpas 7 >/dev/null 2>&1 || code=$?
[ "$code" = 2 ] || fail "loop-decide must pass exit 2 through, got $code"
code=0; bash "$rs" loop-next '../x' review >/dev/null 2>&1 || code=$?
[ "$code" = 64 ] || fail "invalid card must exit 64, got $code"
code=0; bash "$rs" loop-add PR-7 'Bad Name' "$(clean 1 A)" >/dev/null 2>&1 || code=$?
[ "$code" = 64 ] || fail "invalid loop name must exit 64, got $code"

echo "PASS: review-loop ($n decide cases, run-state wrappers)"
