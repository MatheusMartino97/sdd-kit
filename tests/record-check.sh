#!/usr/bin/env bash
# record-check.py: which items of a card, plan and PR body need a record, and whether each record holds. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rc="$root/plugins/sdd-kit/scripts/record-check.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: record-check: $1"; exit 1; }
[ -f "$rc" ] || fail "missing $rc"
eq() { [ "$2" = "$3" ] || fail "$1: expected '$3', got '$2'"; }
py() { python3 -c 'import json,sys
d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$@"; }

cat > "$tmp/card.md" <<'EOF'
Assumido: antes do primeiro título
## Critérios de aceite
- [ ] 1. algo
- Assumido: com marcador
* Cortado: exportar em PDF
O relatório anual vira card depois.
EOF
cat > "$tmp/plan.md" <<'EOF'
## Decisões
- Assumido: com marcador
Isso fica em CARD PRÓPRIO.
## Abrir card novo
```
Assumido: dentro de código
novo card
```
| coluna | Assumido: em tabela |
| coluna | fica para um follow-up |
Nada a ver com cardápio novo.
EOF
printf '## Autonomia (standard)\n- Assumido: escolha feita no build\n' > "$tmp/pr.md"
items() { python3 "$rc" items --card "$tmp/card.md" --plan "$tmp/plan.md" --pr-body "$1"; }
items "$tmp/pr.md" > "$tmp/items.json"
eq "items" "$(py "$tmp/items.json" '"|".join(x["fonte"] + ":" + x["item"] for x in d)')" \
  "card:Assumido: antes do primeiro título|card:Assumido: com marcador|card:Cortado: exportar em PDF|card:O relatório anual vira card depois.|plano:Isso fica em CARD PRÓPRIO.|plano:| coluna | fica para um follow-up ||pr:Assumido: escolha feita no build"
eq "ids are 12 hex and unique" "$(py "$tmp/items.json" 'len({x["id"] for x in d if len(x["id"]) == 12}) == len(d)')" True
cat > "$tmp/odd.md" <<'EOM'
#45 vira card próprio
````
```
Assumido: dentro de código
````
~~~
```
Cortado: dentro de código
~~~
**Assumido**: dois pontos fora
_Cortado:_ em itálico
assumido: minúsculo
EOM
eq "odd forms" "$(python3 "$rc" items --card "$tmp/odd.md" | python3 -c 'import json,sys; print("|".join(x["item"] for x in json.load(sys.stdin)))')" \
  "#45 vira card próprio|**Assumido**: dois pontos fora|_Cortado:_ em itálico|assumido: minúsculo"
printf 'nada\n' > "$tmp/none.md"; eq "no item" "$(python3 "$rc" items --card "$tmp/none.md")" "[]"
code=0; python3 "$rc" items --card "$tmp/nope.md" >/dev/null 2>&1 || code=$?; eq "unreadable input" "$code" 2

# ---- the repo the links point to
repo="$tmp/repo"; git init -q -b main "$repo"; mkdir -p "$repo/docs"
printf '# RFC\nA exportação em PDF\n   fica fora desta versão, por decisão do time.\nfim\n' > "$repo/docs/rfc.md"
printf '# Leia\numa frase da raiz do projeto\n' > "$repo/README.md"; ln -s docs/rfc.md "$repo/RFC.md"
git -C "$repo" add .; git -C "$repo" -c user.name=t -c user.email=t@example.com commit -qm rfc
git -C "$repo" branch feat/x
git -C "$repo" remote add origin https://github.com/example/app.git
printf 'rascunho não commitado, com um trecho longo\n' > "$repo/docs/solto.md"
printf 'Card 9: relatório anual, prometido no PR 3\n' > "$tmp/card9.txt"
URL=https://tracker.example/card/9

# every item answered; $1 = python that edits the list `d` before it is written
answers() {
  python3 - "$tmp/items.json" "$tmp/a.json" "$URL" "${1:-pass}" <<'PY'
import json, sys
items, out, url, change = sys.argv[1:]
d = []
for x in json.load(open(items)):
    a = {"id": x["id"], "item": x["item"], "tipo": "nenhum", "link": None, "trecho": None, "motivo": "escolha reversível, sem regra contrária"}
    if "PDF" in x["item"]:
        a.update(tipo="desvio", link="docs/rfc.md:2", trecho="A exportação em PDF fica fora desta versão", motivo=None)
    if "anual" in x["item"]:
        a.update(tipo="card", link=url, trecho="relatório anual, prometido", motivo=None)
    d.append(a)
d.append({"id": None, "item": "commit sem prefixo", "tipo": "desvio", "link": "docs/rfc.md#L2", "trecho": "por decisão do time", "motivo": None})
pdf = next(x for x in d if "PDF" in x["item"]); card = next(x for x in d if x["tipo"] == "card"); none = d[0]
exec(change)
json.dump(d, open(out, "w"), ensure_ascii=False)
PY
}
check() { python3 "$rc" check "$tmp/a.json" --card "$tmp/card.md" --plan "$tmp/plan.md" --pr-body "$tmp/pr.md" --repo "$repo" "$@"; }
F=(--fonte "$URL=$tmp/card9.txt")
ok() { answers "$2"; check "${F[@]}" > "$tmp/out" 2>&1 || fail "$1: expected ok, got $(cat "$tmp/out")"; }
no() { local c=0; answers "$2"; check "${F[@]}" > "$tmp/out" 2>&1 || c=$?; eq "$1 (exit)" "$c" 1; grep -qF -- "$3" "$tmp/out" || fail "$1: missing '$3' in $(cat "$tmp/out")"; }
ok "complete" pass
ok "plain path" 'pdf["link"]="docs/rfc.md"'
ok "blob url of this repo" 'pdf["link"]="https://github.com/Example/App/blob/main/docs/rfc.md#L2"'
ok "branch with a slash" 'pdf["link"]="https://github.com/example/app/blob/feat/x/docs/rfc.md"'
ok "line range" 'pdf["link"]="docs/rfc.md:1-3"'
ok "line range with a hash" 'pdf["link"]="docs/rfc.md#L1-L3"'
ok "symlink inside the repo" 'pdf["link"]="RFC.md"'
no "a shorter path is another file" 'pdf.update(link="https://github.com/example/app/blob/main/packages/foo/README.md", trecho="uma frase da raiz do projeto")' "packages/foo/README.md"
no "another text under the same id" 'pdf["item"]="outra coisa"' "outra coisa"
no "unknown id" 'pdf["id"]="abcdefabcdef"' "abcdefabcdef"
no "extra answer without a text" 'd[-1]["item"]=" "' "item"
printf 'O relatório anual vira card depois.\n' > "$tmp/self.txt"; F+=(--fonte "https://tracker.example/self=$tmp/self.txt")
no "the promise is not its own proof" 'card.update(link="https://tracker.example/self", trecho="O relatório anual vira card depois.")' "promise"
for l in docs/solto.md https://github.com/example/app/blob/main/docs/solto.md; do
  answers pass; code=0; check "${F[@]}" --fonte "$l=$repo/docs/solto.md" >/dev/null 2>&1 || code=$?; eq "--fonte for a file of this repo ($l)" "$code" 64; done
answers 'pdf["id"]=[1]'; code=0; check "${F[@]}" >/dev/null 2>&1 || code=$?; eq "id of the wrong type" "$code" 2
no "item left out" 'd.remove(pdf)' "exportar em PDF"
no "unknown type" 'pdf["tipo"]="talvez"' "exportar em PDF"
no "nenhum without a reason" 'none["motivo"]=" "' "antes do primeiro título"
no "no link" 'pdf["link"]=None' "exportar em PDF"
no "no quote" 'pdf["trecho"]=""' "exportar em PDF"
no "short quote" 'pdf["trecho"]="A exportaçã"' "12"
no "quote not there" 'pdf["trecho"]="A exportação em planilha"' "docs/rfc.md"
no "missing file" 'pdf["link"]="docs/nada.md"' "docs/nada.md"
no "not committed" 'pdf.update(link="docs/solto.md", trecho="com um trecho longo")' "docs/solto.md"
no "outside the repo" 'pdf["link"]="../card.md"' "../card.md"
no "line past the end" 'pdf["link"]="docs/rfc.md:99"' "99"
no "card url with no source" 'card["link"]="https://tracker.example/card/10"' "https://tracker.example/card/10"
no "blob url of another repo" 'pdf["link"]="https://github.com/other/app/blob/main/docs/rfc.md"' "other/app"
no "two problems, two lines" 'pdf["link"]=None; card["link"]=None' "anual"
eq "one line per problem" "$(grep -c '^record-check: ' "$tmp/out")" 2
printf '{' > "$tmp/a.json"; code=0; check >/dev/null 2>&1 || code=$?; eq "unreadable answers" "$code" 2
code=0; python3 "$rc" check >/dev/null 2>&1 || code=$?; eq "usage" "$code" 64

# ---- the PR section: only deviations and cards; reading it back lists nothing new
answers pass; python3 "$rc" table "$tmp/a.json" > "$tmp/table.md"
grep -qxF '## Decisões registradas' "$tmp/table.md" || fail "table title"
eq "table rows" "$(grep -c '^| \(desvio\|card\) |' "$tmp/table.md")" 3
grep -qF "$URL" "$tmp/table.md" || fail "table link"
{ cat "$tmp/pr.md" "$tmp/table.md"; printf '## Risco de merge\nAssumido: depois da seção\n'; } > "$tmp/pr2.md"
eq "generated section is not read back" "$(items "$tmp/pr2.md" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')" 8
echo '[]' > "$tmp/e.json"; python3 "$rc" table "$tmp/e.json" | grep -qxF 'Nenhum desvio nem card prometido.' || fail "empty table"
grep -qF 'record-check.py check' "$root/plugins/sdd-kit/skills/pr/SKILL.md" || fail "the pr stage does not run record-check.py check"
echo "record-check: green"
