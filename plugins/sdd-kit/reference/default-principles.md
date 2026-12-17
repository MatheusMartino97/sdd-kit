# Default principles

Every `standard` plan carries these without listing them; its `Princípios` section names only the exceptions the user approved. `sdd-kit:build` and `sdd-kit:review` apply them without asking.

1. Only what the action did counts. A step, write or check is done when its own result says so (exit code, returned id, the row it wrote), never because it was called or because a later step assumes it.
2. Facts are looked up, never asked. Code, config, card text and tool output answer them; only decisions go to the user.
3. A reversible choice inside the card's scope is decided and recorded as `Assumido: ...` (groom and design: under the card's `Decisões`; build: as an `Assumido:` line in the PR body), so the user can overrule it without being asked.
4. An unknown result becomes a typed marker the plan's results table names, never a silent success, a guessed default or an empty value read as zero.
5. Never weaken a test, an assertion or the gate to make it pass.
