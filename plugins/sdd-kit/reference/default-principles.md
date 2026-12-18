# Default principles

Every `standard` plan carries these without listing them; its `Princípios` section names only the exceptions the user approved. `sdd-kit:build` and `sdd-kit:review` apply them without asking.

1. Only what the action did counts. A step, write or check is done when its own result says so (exit code, returned id, the row it wrote), never because it was called or because a later step assumes it.
2. Facts are looked up, never asked. Code, config, card text and tool output answer them; only decisions go to the user.
3. A reversible choice inside the card's scope is decided and recorded as `Assumido: ...` (groom and design: under the card's `Decisões`; build: as an `Assumido:` line in the PR body), so the user can overrule it without being asked.
4. An unknown result becomes a typed marker the plan's results table names, never a silent success, a guessed default or an empty value read as zero.
5. Never weaken a test, an assertion or the gate to make it pass.

## Humanize pass

Applies to text a person reads: RFC, ADR, PRD, the prose of a card body and of a plan, PR body. Never to skills, agents, event blocks or the lines scripts read.

1. A `humanize` skill is available in the session: run it on the document. Otherwise apply these rules yourself: short sentences, active voice, one idea per sentence, every term a reader outside the team would not know explained once, no filler or hedging, no item cited only by its number (write the item out).
2. Keep verbatim: headings, field labels and keys (`critérios:`, `arquivos:`, `sha256:`, `prova:`, `done_when` blocks, `Trilha:`, `Fonte:`), code, commands, paths, test names, numbers, links, quoted text.
3. Meaning never changes: a sentence the pass cannot simplify without changing what it binds stays as it is.
4. Then rerun the document's script (`ready-check.py`, `plan-check.py`) when one applies, and the goldfish freshness check (`sdd-kit:goldfish`, section 5).
