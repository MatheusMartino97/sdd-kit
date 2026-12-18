#!/usr/bin/env bash
# plan-check exits 0 when every criterion has a step and a proof and every step lists its files; 1 with gaps.
set -euo pipefail
pc="$(cd "$(dirname "$0")/.." && pwd)/plugins/sdd-kit/scripts/plan-check.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }

cat > "$tmp/card.md" <<'EOF'
## Problema
Exportação ignora o filtro.
## Critérios de aceite
- [ ] Quando o filtro está ativo, a exportação deve conter só as linhas filtradas · prova: tests/export.test.ts::exports only filtered rows
- [ ] Quando não há filtro, a exportação deve conter as 3 linhas do fixture · prova: `npm test -- export`
## Como verificar
```done_when
npm test -- export
```
EOF
mkdir -p "$tmp/repo/tests"; printf 'test("exports only filtered rows", () => {});\n' > "$tmp/repo/tests/export.test.ts"
h=$(sha256sum "$tmp/repo/tests/export.test.ts" | cut -c1-12)

# ---- good plan, posted as a comment block
cat > "$tmp/plan.md" <<EOF
<!-- sdd-kit:plan v1 -->
## Objetivo
Exportar só as linhas filtradas.
## Arquivos que mudam
- src/export.ts · Mudar · aplica o filtro
- tests/export.test.ts · Criar · teste de aceite
## Passos
1. Aplicar o filtro antes de gerar o CSV · critérios: 1, 2 · arquivos: src/export.ts
2. Escrever o teste de aceite vermelho · critérios: 1 · arquivos: tests/export.test.ts
## Testes novos
- tests/export.test.ts · exports only filtered rows · prova o critério 1 · falha hoje porque exporta tudo
## Testes de aceite
- tests/export.test.ts · exports only filtered rows · critérios: 1 · sha256: $h
## Riscos
- nenhum
## Como verificar
\`\`\`done_when
npm test -- export
\`\`\`
<!-- /sdd-kit:plan -->
sdd-kit:plan-approved 0123456789ab
EOF
out=$(python3 "$pc" "$tmp/card.md" "$tmp/plan.md" --repo "$tmp/repo") || { echo "$out"; fail "good plan: expected exit 0"; }
[ "$out" = "plan-check: ok" ] || fail "good plan: expected 'plan-check: ok', got: $out"

# ---- locked test edited -> gap under --repo
printf '// weakened\n' >> "$tmp/repo/tests/export.test.ts"
set +e; out=$(python3 "$pc" "$tmp/card.md" "$tmp/plan.md" --repo "$tmp/repo"); code=$?; set -e
[ "$code" = 1 ] && printf '%s\n' "$out" | grep -qF "changed since plan approval" || { echo "$out"; fail "edited locked test: expected a failure"; }
python3 "$pc" "$tmp/card.md" "$tmp/plan.md" >/dev/null || fail "without --repo the lock is not checked: expected exit 0"

# ---- bad plan: criterion 2 uncovered and unproven, step without files, file not listed, no sha, no done_when
cat > "$tmp/bad.md" <<'EOF'
## Objetivo
Exportar.
## Arquivos que mudam
- src/export.ts · Mudar · filtro
## Passos
1. Aplicar o filtro · critérios: 1
2. Mexer no util · critérios: 1, 4 · arquivos: src/util.ts
## Testes novos
- tests/export.test.ts · exports only filtered rows · prova o critério 1 · falha hoje porque exporta tudo
## Testes de aceite
- tests/export.test.ts · exports only filtered rows · critérios: 1
## Como verificar
- npm test
EOF
set +e; out=$(python3 "$pc" "$tmp/card.md" "$tmp/bad.md"); code=$?; set -e
[ "$code" = 1 ] || { echo "$out"; fail "bad plan: expected exit 1, got $code"; }
for want in \
  "plan-check: passo 1: no \`arquivos:" \
  "plan-check: passo 2: file \`src/util.ts\` is not in" \
  "plan-check: passo 2: criterion 4 does not exist" \
  "plan-check: critério 2: no plan step serves it" \
  "plan-check: critério 2: no named test or done_when command proves it" \
  "plan-check: Testes de aceite: no \`sha256:" \
  "plan-check: Como verificar: no fenced \`done_when\`"; do
  printf '%s\n' "$out" | grep -qF -- "$want" || { echo "$out"; fail "bad plan: missing line '$want'"; }
done

# ---- deferred proof: `após a review: <qa|ship|accept>` in place of sha256
deferred() { # deferred <stage> <done_when command> -> plan file
  sed -e "s#sha256: $h#após a review: $1#" -e "s#^npm test -- export\$#$2#" "$tmp/plan.md" > "$tmp/deferred.md"; }
for st in qa ship accept; do
  deferred "$st" "npm test -- export"
  out=$(python3 "$pc" "$tmp/card.md" "$tmp/deferred.md" --repo "$tmp/repo") || { echo "$out"; fail "deferred $st: expected exit 0"; }
done
deferred deploy "npm test -- export"
set +e; out=$(python3 "$pc" "$tmp/card.md" "$tmp/deferred.md"); code=$?; set -e
[ "$code" = 1 ] && printf '%s\n' "$out" | grep -qF "unknown stage" || { echo "$out"; fail "deferred to an unknown stage: expected a gap"; }
deferred qa "npx vitest tests/export.test.ts"
set +e; out=$(python3 "$pc" "$tmp/card.md" "$tmp/deferred.md"); code=$?; set -e
[ "$code" = 1 ] && printf '%s\n' "$out" | grep -qF "is in done_when" || { echo "$out"; fail "deferred test in done_when: expected a gap"; }

# ---- more than 7 steps; usage error
{ echo "## Objetivo"; echo "x"; echo "## Arquivos que mudam"; echo "- a.ts · Mudar · x"; echo "## Passos"
  for i in 1 2 3 4 5 6 7 8; do echo "$i. passo · critérios: 1, 2 · arquivos: a.ts"; done
  echo "## Testes de aceite"; echo "- nenhum"; echo "## Como verificar"; echo '```done_when'; echo "npm test -- export"; echo '```'; } > "$tmp/long.md"
set +e; out=$(python3 "$pc" "$tmp/card.md" "$tmp/long.md"); code=$?; set -e
[ "$code" = 1 ] && printf '%s\n' "$out" | grep -qF "8 steps (max 7)" || { echo "$out"; fail "long plan: expected the 7-step alarm"; }
set +e; python3 "$pc" "$tmp/card.md" 2>/dev/null; code=$?; set -e
[ "$code" = 2 ] || fail "one argument: expected exit 2, got $code"

echo "PASS: plan-check (good, locked test, deferred, bad, long, usage)"
