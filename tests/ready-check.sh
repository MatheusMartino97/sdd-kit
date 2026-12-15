#!/usr/bin/env bash
# ready-check exits 0 on a hermetic card body, 1 with one line per failure on a bad one, 0 for --track trivial.
set -euo pipefail
rc="$(cd "$(dirname "$0")/.." && pwd)/plugins/sdd-kit/scripts/ready-check.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }

# ---- good card (original request above a --- line, groomed part below)
cat > "$tmp/good.md" <<'EOF'
## Pedido
O botão de exportar não respeita o filtro?

---
## Problema
Quem exporta relatórios recebe todas as linhas, não só as filtradas; acontece toda semana.
## O que entrega
A exportação CSV traz só as linhas que o filtro mostra.
## Critérios de aceite
- [ ] Quando o filtro de status está ativo, a exportação deve conter só as linhas desse status · prova: tests/export.test.ts::exports only filtered rows
- [ ] Quando não há filtro, a exportação deve conter as 3 linhas do fixture · prova: `npm test -- export`
## Como verificar
```done_when
npm test -- export
! grep -rn TODO src/export
```
Cenário manual: nenhum
## Fora de escopo
- O formato XLSX.
## Decisões
- Assumido: a ordem das colunas fica a atual.
## Termos
- nenhum termo novo
## Áreas de risco
- nenhuma
## Dados e ambiente
- fixture tests/fixtures/rows.json; variável EXPORT_LIMIT
## Reversão
Revert do PR.
## Dependências
- nenhuma
Trilha: standard · ~80 linhas
Fonte: https://example.invalid/doc/1
EOF
out=$(python3 "$rc" "$tmp/good.md") || { echo "$out"; fail "good card: expected exit 0"; }
[ "$out" = "ready-check: ok" ] || fail "good card: expected 'ready-check: ok', got: $out"

# ---- bad card: missing heading, criterion without proof, vague criterion, no done_when, marker, bad track
cat > "$tmp/bad.md" <<'EOF'
## Problema
Exportação lenta.
## O que entrega
TBD
## Critérios de aceite
- [ ] A exportação funciona bem
- [ ] Quando exporto, deve ser rápido · prova: teste
## Como verificar
npm test
## Fora de escopo
## Decisões
- ?
## Termos
- nenhum termo novo
## Áreas de risco
- nenhuma
## Reversão
Revert.
## Dependências
- nenhuma
Trilha: medium
EOF
set +e; out=$(python3 "$rc" "$tmp/bad.md"); code=$?; set -e
[ "$code" = 1 ] || { echo "$out"; fail "bad card: expected exit 1, got $code"; }
for want in \
  "ready-check: Dados e ambiente: missing heading" \
  "ready-check: Fora de escopo: empty" \
  "ready-check: Critérios de aceite: criterion 1 has no \`prova:\`" \
  "ready-check: Critérios de aceite: criterion 1 is vague" \
  "ready-check: Critérios de aceite: criterion 2 is vague" \
  "ready-check: Como verificar: no fenced block tagged \`done_when\`" \
  "ready-check: marcador: \`TBD\`/\`TODO\`" \
  "ready-check: marcador: lone \`?\`" \
  "ready-check: Trilha: track 'medium'" \
  "ready-check: Trilha: missing size estimate"; do
  printf '%s\n' "$out" | grep -qF -- "$want" || { echo "$out"; fail "bad card: missing line '$want'"; }
done

# ---- order and empty done_when
sed -e 's/^## Termos$/## TMP/' -e 's/^## Decisões$/## Termos/' -e 's/^## TMP$/## Decisões/' "$tmp/good.md" > "$tmp/order.md"
set +e; out=$(python3 "$rc" "$tmp/order.md"); code=$?; set -e
[ "$code" = 1 ] && printf '%s\n' "$out" | grep -qF "out of order" || { echo "$out"; fail "order: expected an out-of-order failure"; }
awk '/^npm test -- export$/ || /^! grep/ {next} {print}' "$tmp/good.md" > "$tmp/nocmd.md"
set +e; out=$(python3 "$rc" "$tmp/nocmd.md"); code=$?; set -e
[ "$code" = 1 ] && printf '%s\n' "$out" | grep -qF "done_when\` block has no command" || { echo "$out"; fail "empty done_when: expected a failure"; }

# ---- trivial is exempt; usage errors exit 2
python3 "$rc" "$tmp/bad.md" --track trivial >/dev/null || fail "--track trivial: expected exit 0"
set +e; python3 "$rc" "$tmp/bad.md" --track nope 2>/dev/null; code=$?; set -e
[ "$code" = 2 ] || fail "unknown track: expected exit 2, got $code"
set +e; python3 "$rc" 2>/dev/null; code=$?; set -e
[ "$code" = 2 ] || fail "no argument: expected exit 2, got $code"

echo "PASS: ready-check (good, bad, order, empty done_when, trivial, usage)"
