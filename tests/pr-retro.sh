#!/usr/bin/env bash
# pr-retro.py check / lessons, run-state.sh follow-end / follow-retro, and the two triggers of the PR retro. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
k="$root/plugins/sdd-kit"; pr="$k/scripts/pr-retro.py"; rs="$k/scripts/run-state.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: pr-retro: $1"; exit 1; }
[ -f "$pr" ] || fail "missing $pr"
eq() { [ "$2" = "$3" ] || fail "$1: expected '$3', got '$2'"; }
L="$tmp/lessons"; mkdir -p "$L/pr"

retro() { # retro <file> <items of the third section> [extra lines]
  { printf '# Retro do PR 3\n\n## O que acertamos\n- plano fechado antes do código\n\n## O que o kit facilitou\n- vigia do PR\n\n'
    printf '## O que o kit dificultou ou deixou passar\n%s\n\n## Propostas para o kit\n- [plano-sem-dono] pedir o dono no plano · resposta: pendente\n\n' "$2"
    printf '## O que não deu para medir\n- tempo de review\n'; for _ in $(seq 1 "${3:-0}"); do echo "- linha"; done; } > "$1"; }
ITEM='- [plano-sem-dono] plano sem dono · causa raiz: o modelo não pede · evidência: PR 3'
check() { python3 "$pr" check "$1" --track "${2:-standard}" --dir "$L"; }
ok() { check "${@:2}" > "$tmp/out" 2>&1 || fail "$1: $(cat "$tmp/out")"; eq "$1" "$(cat "$tmp/out")" ok; }
no() { local c=0; check "$3" "${4:-standard}" > "$tmp/out" 2>&1 || c=$?; eq "$1 (exit)" "$c" 1; grep -qF -- "$2" "$tmp/out" || fail "$1: missing '$2' in $(cat "$tmp/out")"; }

a="$L/pr/h_o_r-3.md"; retro "$a" "$ITEM"; ok "complete" "$a"
retro "$L/pr/none.md" "- nada"; ok "nothing went wrong" "$L/pr/none.md"; rm "$L/pr/none.md"
x="$tmp/x.md"
grep -v '^## O que o kit facilitou' "$a" > "$x"; no "missing section" "O que o kit facilitou" "$x"
sed 's/ · causa raiz: [^·]*·/ ·/' "$a" > "$x"; no "no root cause" "causa raiz" "$x"
sed 's/causa raiz: [^·]*·/causa raiz: ·/' "$a" > "$x"; no "empty root cause" "causa raiz" "$x"
sed 's/ · evidência: .*//' "$a" > "$x"; no "no evidence" "evidência" "$x"
sed 's/^- \[plano-sem-dono\] plano/- plano/' "$a" > "$x"; no "no key" "chave" "$x"
sed 's/resposta: pendente/resposta: talvez/' "$a" > "$x"; no "unknown answer" "resposta" "$x"

sed 's/\[plano-sem-dono\] plano/[revisão-tardia] plano/' "$a" > "$x"; no "key with an accent" "sem acento" "$x"
sed '/^- vigia do PR/d' "$a" > "$x"; no "empty section" "O que o kit facilitou" "$x"

# size: every non-empty line counts, titles included (the base has 11)
for t in trivial:15 fix:40 incident:40 standard:80 architecture:80; do
  max=${t#*:}; retro "$tmp/size.md" "- nada" $((max - 11)); ok "at the limit of ${t%:*}" "$tmp/size.md" "${t%:*}"
  retro "$tmp/size.md" "- nada" $((max - 10)); no "above the limit of ${t%:*}" "$max" "$tmp/size.md" "${t%:*}"; done
rc=0; check "$a" outra >/dev/null 2>&1 || rc=$?; eq "unknown track" "$rc" 2
rc=0; check "$tmp/nope.md" >/dev/null 2>&1 || rc=$?; eq "unreadable file" "$rc" 2

# a repeated lesson says so; the first retro stays valid
b="$L/pr/h_o_r-4.md"; retro "$b" "$ITEM"; no "repeated key without the mark" "repetida" "$b"
retro "$b" "$ITEM · repetida: pr/h_o_r-3.md"; ok "repeated key with the mark" "$b"; ok "the original still passes" "$a"
retro "$b" "$ITEM · repetida: pr/nada.md"; no "the mark points nowhere" "pr/nada.md" "$b"
retro "$b" "$ITEM · repetida: ../x.md"; no "the mark leaves the folder" "../x.md" "$b"
retro "$b" "$ITEM · repetida: pr/h_o_r-4.md"; no "the mark points to itself" "pr/h_o_r-4.md" "$b"
retro "$b" "$ITEM · repetida: pr/h_o_r-3.md"
printf '# Retro\n\n## 1. Rodadas demais\ntexto\n### 2. Plano sem dono\n## Outra coisa\n' > "$L/2026-01-02.md"
retro "$b" "$ITEM · repetida: 2026-01-02.md"; ok "the mark may point to a cadence retro" "$b"

# a key used before only with the mark still counts, but not against the retro the mark points to
c="$L/pr/h_o_r-5.md"; sed 's/plano-sem-dono/rodadas/' "$b" > "$L/pr/h_o_r-2.md"; retro "$c" "${ITEM/plano-sem-dono/rodadas}"
no "key seen only with the mark" "h_o_r-2.md" "$c"; rm "$c" "$L/pr/h_o_r-2.md"

# lessons
out=$(python3 "$pr" lessons --dir "$L")
grep -qxF -- '- · Rodadas demais · 2026-01-02.md' <<<"$out" && grep -qxF -- '- · Plano sem dono · 2026-01-02.md' <<<"$out" || fail "lessons without a key: $out"
grep -qxF 'plano-sem-dono · plano sem dono · pr/h_o_r-3.md' <<<"$out" || fail "lessons with a key: $out"
eq "lesson count" "$(wc -l <<<"$out" | tr -d ' ')" 4
eq "no folder" "$(python3 "$pr" lessons --dir "$tmp/none")" ""
echo '# solta' > "$L/solta.md"; python3 "$pr" lessons --dir "$L" 2>&1 >/dev/null | grep -qF solta.md || fail "a file without lessons must warn"

# follow-end and follow-retro are idempotent, and work without a follow-up
git init -q "$tmp/repo"; cd "$tmp/repo"
bash "$rs" follow-start c1 --repo o/r --pr 3 --session s1 >/dev/null; f=.git/sdd-kit/c1/follow.jsonl
for _ in 1 2; do bash "$rs" follow-end c1 --outcome merged --sha abc1234; bash "$rs" follow-retro c1 --file "$a"; done
eq "no repeated line" "$(wc -l < "$f" | tr -d ' ')" 3
echo '{"outcome":"closed"}' > .git/sdd-kit/c1/follow.outcome
bash "$rs" follow-start c1 --repo o/r --pr 4 --session s1 >/dev/null
[ ! -e .git/sdd-kit/c1/follow.outcome ] || fail "a new follow-up must drop the outcome read before"
bash "$rs" follow-retro c1 --file "$a" --pr 3; eq "the retro of an older PR is not this one's" "$(wc -l < "$f" | tr -d ' ')" 4
bash "$rs" follow-retro c1 --file "$a" --pr 4; eq "the retro of the followed PR" "$(wc -l < "$f" | tr -d ' ')" 5
for c in "follow-end c2 --outcome merged" "follow-retro c2 --file $a"; do
  bash "$rs" $c 2>&1 | grep -qF 'sem acompanhamento' || fail "$c without a follow-up must say so and exit 0"; done
[ ! -e .git/sdd-kit/c2/follow.jsonl ] || fail "nothing to record without a follow-up"

for s in ship follow; do for w in 'sdd-kit:retro' 'pr <n>'; do grep -qF "$w" "$k/skills/$s/SKILL.md" || fail "$s does not call $w"; done; done
for w in 'kit-lessons/pr/' 'pr-retro.py check' 'follow-retro'; do grep -qF "$w" "$k/skills/retro/SKILL.md" || fail "retro does not name $w"; done
echo "pr-retro: green"
