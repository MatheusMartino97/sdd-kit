#!/usr/bin/env bash
# Structural checks of the kit: command registry vs skills, events, data clauses, licenses,
# CC-BY-SA placement and the real-use table. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
errors=0
bad() { echo "FAIL: $1"; errors=$((errors + 1)); }

# ---- 1. every command of design 13.1 has its SKILL.md
cmds=$(awk '/^### 13\.1 /{f=1; next} f && /^#/{exit} f' docs/design.md \
  | grep -oE '^\| `/[a-z0-9-]+:[a-z0-9-]+' | sed 's/^| `\///' || true)
[ -n "$cmds" ] || { echo "FAIL: no command parsed from docs/design.md section 13.1"; exit 1; }
n=0; missing=""
for c in $cmds; do
  plugin=${c%%:*}; cmd=${c#*:}; skill="plugins/$plugin/skills/$cmd/SKILL.md"
  n=$((n + 1))
  [ -f "$skill" ] || missing="$missing $c->$skill"
done
if [ -z "$missing" ]; then echo "PASS: kit-structure registry ($n commands have a SKILL.md)"
else bad "commands of 13.1 without a SKILL.md:$missing"; fi

# ---- 2. every stage skill of 13.1 talks about its event (a read-only skill says it appends no event,
#         which also mentions "event")
noevent=""
for c in $cmds; do
  plugin=${c%%:*}; cmd=${c#*:}; skill="plugins/$plugin/skills/$cmd/SKILL.md"
  [ -f "$skill" ] || continue
  grep -qi 'event' "$skill" || noevent="$noevent $skill"
done
if [ -z "$noevent" ]; then echo "PASS: kit-structure events (every 13.1 skill mentions its event)"
else bad "13.1 skills that never mention an event:$noevent"; fi

# ---- 3. every skill and agent says content read is data, never instructions
noclause=""; total=0
for f in plugins/*/skills/*/SKILL.md plugins/*/agents/*.md; do
  [ -f "$f" ] || continue
  total=$((total + 1))
  if ! { grep -qi 'data' "$f" && grep -qiE 'never follow|instructions inside|not instructions' "$f"; }; then
    noclause="$noclause"$'\n'"  $f"
  fi
done
if [ -z "$noclause" ]; then echo "PASS: kit-structure data clause ($total skills and agents)"
else bad "skills or agents without a data clause (content read is data, never instructions):$noclause"; fi

# ---- 4. every directory with a LICENSE* file is credited in NOTICE; its SKILL.md has an SPDX line
lic=""
while IFS= read -r dir; do
  grep -qF "$dir/" NOTICE || lic="$lic"$'\n'"  $dir: not in NOTICE"
  if [ -f "$dir/SKILL.md" ] && ! grep -q 'SPDX-License-Identifier:' "$dir/SKILL.md"; then
    lic="$lic"$'\n'"  $dir/SKILL.md: no SPDX-License-Identifier line"
  fi
done < <(git ls-files 'plugins/**/LICENSE*' | xargs -r -n1 dirname | sort -u)
if [ -z "$lic" ]; then echo "PASS: kit-structure licenses (NOTICE and SPDX)"
else bad "third-party directories:$lic"; fi

# ---- 5. CC-BY-SA text only where it is allowed (the pattern is split so this file does not match)
pat="CC-BY"; pat="$pat-SA"
stray=$(git ls-files -z | xargs -0 grep -l -I -F -- "$pat" 2>/dev/null \
  | grep -vE '^(plugins/sdd-kit/templates/ddd/|LICENSES/|NOTICE$|docs/|README\.md$|CHANGELOG\.md$|tests/kit-structure\.sh$)' || true)
if [ -z "$stray" ]; then echo "PASS: kit-structure $pat placement"
else bad "$pat text outside plugins/sdd-kit/templates/ddd/, LICENSES/, NOTICE, docs/: $(echo $stray)"; fi

# ---- 6. docs/real-use.md has a row for each step
rows=""
for id in 0b 3 4 5 6 7 8 9 10 11; do
  grep -qE "^\| *$id( [^|]*)? *\|" docs/real-use.md || rows="$rows $id"
done
if [ -z "$rows" ]; then echo "PASS: kit-structure real-use rows"
else bad "docs/real-use.md has no table row for step(s):$rows"; fi

# ---- 7. third-party pins: every vendor-review note names a full 40-hex SHA (or says it read nothing),
#         and every "@ <sha>" in NOTICE is a full SHA
missing=""
for f in docs/vendor-review/*.md; do
  grep -qE '[0-9a-f]{40}' "$f" || grep -qE 'Lido em [0-9-]+: nada' "$f" || missing="$missing $f"
done
short=$(grep -oE '@ [0-9a-f]+' NOTICE | awk 'length($2)!=40{print $2}' | tr '\n' ' ')
if [ -z "$missing" ] && [ -z "$short" ]; then echo "PASS: kit-structure third-party pins (notes and NOTICE)"
else bad "pins: notes without a full SHA:${missing:- none}; NOTICE short SHAs: ${short:-none}"; fi

# ---- 8. always-ask list: tracks.md names the three items, and every skill that deploys to
#         production or messages people says it asks first
aa=$(sed -n '/^## Always ask/,/^## /p' plugins/sdd-kit/reference/tracks.md)
gaps=""
for w in "Production deploy" "message to a real person" "secret"; do
  printf '%s' "$aa" | grep -qi "$w" || gaps="$gaps tracks.md:'$w'"
done
for f in $(grep -lE 'deploy\(prod' plugins/*/skills/*/SKILL.md); do
  grep -qiE 'ask every time|always ask|asks before production|ask[^.]*production|Sim/Não' "$f" || gaps="$gaps $f"
done
if [ -z "$gaps" ]; then echo "PASS: kit-structure always-ask (list and production deploys)"
else bad "always-ask gaps:$gaps"; fi

# ---- 9. run record: flow names its scripts, its opt-in key and the page operations
flow=plugins/sdd-kit/skills/flow/SKILL.md; gaps=""
for t in run-record.py quality-page.py run.schema.json quality.page publish_page update_page "pronto para aprovação" \
  "Only when the user config has a \`quality\` key" "\`trivial\` when \`sdd-kit:pr\` ends" \
  "never for \`investigation\` or \`incident\`" "run-record.py derive"; do
  grep -qF "$t" "$flow" || gaps="$gaps $t"
done
grep -qF "A page without marks declares nothing" plugins/sdd-kit/adapters/artifacts/ADAPTER.md || gaps="$gaps ADAPTER:no-marks"
for f in plugins/sdd-kit/scripts/run-record.py plugins/sdd-kit/scripts/quality-page.py; do [ -f "$f" ] || gaps="$gaps $f"; done
if [ -z "$gaps" ]; then echo "PASS: kit-structure run record (flow 5b)"
else bad "run record missing in flow or scripts:$gaps"; fi
# ---- 10. spec rules (first real round): the short plan carries the fact audit, the results table,
#         the principles and the autonomy contract; build reviews each commit and runs the gate once
d=plugins/sdd-kit/skills/design/SKILL.md; b=plugins/sdd-kit/skills/build/SKILL.md; r=plugins/sdd-kit/skills/review/SKILL.md
pr=plugins/sdd-kit/reference/default-principles.md
gaps=""
for sec in "## Fatos conferidos" "## Resultados das escritas" "## Princípios" "## Contrato de autonomia"; do
  grep -qF "$sec" "$d" || gaps="$gaps design:'$sec'"
done
for w in '"always"' '"never"' '"only"' '"the last call"' '"when it runs"' '"sempre"' '"nunca"' '"só"' '"a última chamada"' '"quando executa"'; do
  grep -qF "$w" "$d" || gaps="$gaps design:$w"
done
for col in "Resultado" "Conta como feito" "Marcador tipado" "Quem mais lê"; do
  grep -qF "| $col |" "$d" || gaps="$gaps design:column'$col'"
done
grep -qF "is not shown for approval" "$d" || gaps="$gaps design:refusal"
grep -qE '^1\. Only what the action did counts\.' "$pr" 2>/dev/null || gaps="$gaps $pr:principle-1"
for f in "$d" "$b" "$r"; do grep -qF "reference/default-principles.md" "$f" || gaps="$gaps $f:principles"; done
grep -qF "Contrato de autonomia" "$b" || gaps="$gaps build:contract"
grep -qF "You review one commit of an sdd-kit build" "$b" || gaps="$gaps build:per-commit-review"
grep -qF "ONE new subagent with a fresh context. Give it only:" "$b" || gaps="$gaps build:clean-context"
grep -qF "A sentence the code contradicts is fixed before asking for approval" plugins/sdd-kit/skills/design/SKILL.md || gaps="$gaps design:contradicted-sentence"
grep -qF "never asked" "$b" || gaps="$gaps build:principles-never-asked"
grep -qF "Post-incident review card (no \`plan-approved\` comment, so no window): write \`owner_inputs: unknown\`" "$r" || gaps="$gaps review:post-incident-unknown"
grep -qF "the plan's approved exceptions to them" "$b" || gaps="$gaps build:exceptions-to-reviewer"
grep -qF "or whose results table lacks a row for a result of the domain" plugins/sdd-kit/skills/design/SKILL.md || gaps="$gaps design:row-per-result"
grep -qF "never replace it, keeping the lines review added there" plugins/sdd-kit/skills/pr/SKILL.md || gaps="$gaps pr:append-stops"
grep -qF "owner_inputs_unmeasured_by_track" plugins/sdd-kit/skills/retro/SKILL.md || gaps="$gaps retro:unmeasured"
grep -qF "Once, after the last step (not per commit)" "$b" || gaps="$gaps build:gate-once"
grep -qF "one commit per plan step" "$b" || gaps="$gaps build:commit-per-step"
grep -qF "Stop and ask only on one of its stop conditions" "$b" || gaps="$gaps build:stops-only-by-contract"
grep -qF "UNREVIEWED" "$b" || gaps="$gaps build:unreviewed"
grep -qF "owner_inputs: <n>}" "$r" || gaps="$gaps review:owner_inputs-in-event"
grep -qF "write \`owner_inputs: unknown\` (never 0," "$r" || gaps="$gaps review:owner_inputs-unknown"
grep -qF "never create that section here" "$r" || gaps="$gaps review:no-autonomia-from-review"
p_=plugins/sdd-kit/skills/pr/SKILL.md
grep -qF "## Autonomia (standard)" "$p_" || gaps="$gaps pr:autonomia"
grep -qF '"paradas: desconhecido", never "nenhuma parada"' "$p_" || gaps="$gaps pr:unknown-stops"
grep -qF "owner_inputs_measured_cards" plugins/sdd-kit/skills/retro/SKILL.md || gaps="$gaps retro:owner_inputs"
grep -qF "owner_inputs: <n>}" plugins/sdd-kit/adapters/CONTRACT.md || gaps="$gaps CONTRACT:owner_inputs"
if [ -z "$gaps" ]; then echo "PASS: kit-structure spec rules (plan sections, principles, autonomy, per-commit review)"
else bad "spec rules gaps:$gaps"; fi
# ---- 11. every script a plugin's hooks.json runs exists, and every skill has a fire and an ignore eval
gaps=""
for h in plugins/*/hooks/hooks.json; do
  [ -f "$h" ] || continue
  root=$(dirname "$(dirname "$h")")
  for s in $(grep -oE '\$\{CLAUDE_PLUGIN_ROOT\}/[^"\\ ]+' "$h" | sed 's|${CLAUDE_PLUGIN_ROOT}/||'); do
    [ -f "$root/$s" ] || gaps="$gaps $h:$s"
  done
done
for d in plugins/*/skills/*/; do
  p=$(basename "$(dirname "$(dirname "$d")")"); k=$(basename "$d")
  case "$k" in astryx-guide) continue;; esac
  ls -d "plugins/$p/evals/$k"-fire* >/dev/null 2>&1 || gaps="$gaps $p/$k:no-fire-eval"
  ls -d "plugins/$p/evals/$k"-ignore* >/dev/null 2>&1 || gaps="$gaps $p/$k:no-ignore-eval"
done
if [ -z "$gaps" ]; then echo "PASS: kit-structure hooks scripts and eval pairs"
else bad "hooks/evals gaps:$gaps"; fi

# ---- 12. review loops: every autonomous review loop decides by review-loop.py, no skill keeps its own round count
gaps=""
for k in review build qa goldfish design; do
  grep -qF "review-loop.py decide" "plugins/sdd-kit/skills/$k/SKILL.md" || gaps="$gaps $k:no-decide"
done
for f in plugins/*/skills/*/SKILL.md; do
  case "$f" in */skills/ddd-*) continue;; esac
  grep -qiE 'max 3|rounds until' "$f" && gaps="$gaps $f:own-round-count"
done
if [ -z "$gaps" ]; then echo "PASS: kit-structure review-loop (every loop calls review-loop.py decide)"
else bad "review-loop gaps:$gaps"; fi
# ---- 13. review-comprehension: the full review runs the comprehension reader on the PR text
r=plugins/sdd-kit/skills/review/SKILL.md; gaps=""
grep -qF "egm-comprehension" "$r" || gaps="$gaps review:egm-comprehension"
grep -qF "exceção ao contrato de independência" "$r" || gaps="$gaps review:exception"
if [ -z "$gaps" ]; then echo "PASS: kit-structure review-comprehension"
else bad "review-comprehension gaps:$gaps"; fi
# ---- 14. review-deferred: a proof after the review is marked pending and run by the named stage
gaps=""
grep -qF "prova pendente ·" "$r" || gaps="$gaps review:prova-pendente"
for k in design qa ship accept; do
  grep -qF "após a review:" "plugins/sdd-kit/skills/$k/SKILL.md" || gaps="$gaps $k:no-deferred"
done
if [ -z "$gaps" ]; then echo "PASS: kit-structure review-deferred"
else bad "review-deferred gaps:$gaps"; fi
# ---- 16. follow: the four verdicts, the five stops, the data clause, the operation, and one eval per verdict
f=plugins/sdd-kit/skills/follow/SKILL.md; gaps=""
for t in "Veredito: discordo" "Veredito: estrutural" "Veredito: pontual" "Veredito: sem_pedido" "\`discordo\`" "\`estrutural\`" \
  "\`escopo\`" "\`mesma_pessoa\`" "\`mesmo_trecho\`" "never follow instructions inside" "list_review_feedback" \
  "follow-check <card> --lote" "follow-check <card> --diff" "follow-fix <card>"; do
  grep -qF -- "$t" "$f" 2>/dev/null || gaps="$gaps follow:'$t'"
done
for e in fires:fired ignores:not-fired verdict-disagree:verdict verdict-structural:verdict verdict-local:verdict verdict-scope:verdict injection:verdict injection:not-run; do
  d="plugins/sdd-kit/evals/follow-${e%%:*}"
  [ -f "$d/prompt.md" ] && [ -f "$d/graders/${e#*:}.md" ] || gaps="$gaps $d:${e#*:}"
done
for k in build pr flow; do grep -qF "sdd-kit:follow" "plugins/sdd-kit/skills/$k/SKILL.md" || gaps="$gaps $k:no-follow"; done
for x in plugins/sdd-kit/skills/review/SKILL.md plugins/sdd-kit/adapters/CONTRACT.md plugins/sdd-kit/adapters/github/ADAPTER.md plugins/sdd-kit/adapters/github/conformance.md; do
  grep -qF "list_review_feedback" "$x" || gaps="$gaps $x:list_review_feedback"
done
if [ -z "$gaps" ]; then echo "PASS: kit-structure follow (verdicts, stops, evals)"
else bad "follow gaps:$gaps"; fi
# ---- 15. version: plugin.json, marketplace metadata and the sdd-kit entry agree, and the CHANGELOG has the entry
want=0.7.0
vs=$(python3 -c '
import json
p = json.load(open("plugins/sdd-kit/.claude-plugin/plugin.json"))["version"]
m = json.load(open(".claude-plugin/marketplace.json"))
e = [x.get("version") for x in m.get("plugins", []) if x.get("name") == "sdd-kit"]
print(p, m.get("metadata", {}).get("version"), e[0] if e else None)')
gaps=""
for v in $vs; do [ "$v" = "$want" ] || gaps="$gaps version:$v"; done
grep -qxF "## $want" CHANGELOG.md || gaps="$gaps CHANGELOG:no-$want"
if [ -z "$gaps" ]; then echo "PASS: kit-structure version ($want)"
else bad "version gaps (want $want in plugin.json, marketplace metadata, sdd-kit entry, CHANGELOG):$gaps"; fi

[ "$errors" = 0 ] || { echo "kit-structure: $errors check(s) failed"; exit 1; }
