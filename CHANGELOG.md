# Changelog

## 0.7.0

- PR follow-up, from the draft to merge or close: `/sdd-kit:follow` with `pr_follow.py watch`, which runs in the background, waits until the reviewers stop writing and returns one round of comments. Each comment gets a verdict before any change: `discordo` (the user is called with the proof and a ready answer; the kit never answers the reviewer), `estrutural` (stop, root cause, three paths and one recommendation) or `pontual` (fixed at the cause). A request that changes scope, contract, stored data or security always goes to the user. Safety net counted by script: the same person again after a fix, or a second fix on the same stretch, stops the fixes. State in `follow.jsonl` (`run-state.sh follow-*`); a SessionStart reminder and a Stop guard keep the watch alive in plain Claude Code, no app needed.
- Stops are data: new event key `stop: {round, stops}` with kind and origin (`plano`, `revisao`, `comentario`, `desconhecida`); `calibration.py` reports `follow_stops_by_kind` and `follow_stops_by_origin`.
- Decisions on record before the PR goes on: `record-check.py` lists every `Assumido:`, `Cortado:` and promised card in the card, plan and PR body, and refuses a deviation or a card without a link and a literal quote found there. The PR body gains `## Decisões registradas`.
- PR retro: `/sdd-kit:retro pr <n>` after each merge, by `ship` or straight on GitHub (`incident`: after production). Five sections, line limit per track, root cause and evidence per item, repeated lessons marked, kit changes proposed one by one. `pr-retro.py` checks it; the file stays in `~/.local/share/sdd-kit/kit-lessons/pr/`. The cadence retro reads them.
- Adapters: `list_review_feedback`; every kit note on a PR starts with `<!-- sdd-kit:note -->`. Hard gate: unattended sessions cannot dismiss or restart a follow-up, nor record an outcome that neither the watch nor `ship` confirmed.

## 0.6.0

- One stop rule for every autonomous review loop (full and light review, the per-commit review and the security checks of build, QA, goldfish, the RFC review of design): `review-loop.py decide` over an append-only history of rounds prints `convergiu`, `churn`, `teto` or `continua`. Converges after 2 consecutive clean rounds (`--limpas 1` for the goldfish presets card, plan and breakdown), at most 3 extra rounds; a clean round is judged before the fixes, with every expected reviewer run; churn is a new blocker or major sitting on a fix of the previous round. `run-state.sh loop-add`, `loop-next` and `loop-decide` keep the history in the card's run directory (the only path the hard gate allows there) and archive it when a loop ends. A `minor` never opens a round.
- Full review: a comprehension reader (`egm-comprehension`) paraphrases the PR text against the card, the one exception to the independence contract; a paraphrase that does not match is a `major`. Validated findings are routed by a fixed table in `## Act`, before the escalation step.
- A proof that runs only after the review: a `## Testes de aceite` line with `após a review: <qa|ship|accept>` in place of `sha256:`. plan-check accepts it (and refuses the deferred test inside `done_when`); build locks it like `pendente`; review marks the criterion `prova pendente · <etapa>` without blocking `pronto para aprovação`; the named stage runs it (ship before the merge (also the `qa` lines when QA did not run on that head); a red one in accept becomes a `fix` card).

## 0.5.0

- Unattended mode: user config `autonomy: unattended` + `merge_authorizations` (per repo and target, never production); `/sdd-kit:flow --unattended` runs `planned` cards from build to merge. Kit state `planned`; `blocked` with reason codes. Hooks: Stop (`stop-guard.sh`, done_when green on the head) and PreToolUse (`hard-gate.sh`, production, messages, secrets, accept). Run state in the git common dir (`run-state.sh`); retry budgets.
- Hermetic specs: one card template with a `done_when` block, `ready-check.py`, `plan-check.py`, locked acceptance tests. Goldfish review (`/sdd-kit:goldfish`) with six personas copied from the Elephant-Goldfish Model v0.2.0 (Apache-2.0). Planning questions one decision per message (1-3-1, `Decisão k de n`, `planning.max_decisions`). Ponytail `ultra` at groom, `full` at plan and build.
- Events parsed and rendered only by `events.py`, counted only from authorized actors. New adapter operations (`find_pr_by_branch`, `set_pr_draft`, `wait_ci`, `enqueue_merge`, `whoami`, `actor_permission`, ...). `/sdd-kit:status` with a morning digest.
- Project config: `branch_format`, `pr_title_format`, `pr_body_refs`, `merge`, `authorized_actors`, `ci`, `planning`. User-side path now `projects/<host>/<owner>/<repo>.yml` (the 0.3.x path still loads); a derived config is loud and refused in unattended runs.
- Review: a kept blocker is no longer escalated by itself. The card owner fixes it within the `review_rounds` budget; only findings that change scope, a public contract or stored data, or touch security or a risk area go to the user (0.4.0 escalated every blocker the validator marked). Escalations still go into the PR body's `Autonomia` stop list and the full review's `owner_inputs`.
- Repo: pre-push scans only the pushed commits; CI and `scripts/gate.sh` run `tests/run-all.sh`.

## 0.4.0

- Short plan (`standard`) gains four sections, inside the hashed text: fact audit (`file:line` for every "always / never / only / the last call / when it runs" claim), a results table per write or trigger (result, counts as done, typed marker, other readers), principles (defaults in `reference/default-principles.md`, exceptions only) and an autonomy contract. Design refuses a plan without them.
- Build (`standard`): one commit per plan step, each reviewed by a clean-context subagent; stops only on the contract's conditions or an "always ask" item; the gate runs once, after the last step. The PR body gets an `Autonomia` section (per-commit lines, stop list, `Assumido:` lines).
- Review (full) writes `owner_inputs` in its `outcome` line; `calibration.py` reports it per track, with the count of unmeasured cards (newest review event per card; `owner_inputs: unknown`, when the PR body has no stop list, or a newest `standard` review without the key leaves the card not measured, never an older count) and the retro shows it, target 0.
- `calibration.py`: every outcome value must be a count (a non-negative int or 1 to 9 ASCII digits). Floats, bools and negatives, once read through `int()`, now warn and count as 0 (`owner_inputs`: card not measured); the warning names the key.

## 0.3.3

- Registro da rodada e página de qualidade. `schema/run.schema.json` define a linha de cada rodada (inputs do dono depois da aprovação, paradas por causa e se eram evitáveis na spec, rodadas da spec, achados da review por commit, skills usadas e puladas, horas até o PR com CI verde). `scripts/run-record.py` deriva dos eventos o que eles já têm e só grava linha válida, nova e sem termo da denylist. `scripts/quality-page.py` gera a página. O `flow` (4b) registra no fim do `review`, ou do `pr` em `trivial`, e publica de novo o artefato privado. Tudo fica desligado sem a chave `quality` na config de usuário. `tests/run-record.sh` e `tests/quality-page.sh`.

## 0.3.2

- The project config no longer has to live in the repo. Lookup: `$SDD_KIT_PROJECT_CONFIG`, then `.sdd-kit.yml` at the repo root (optional), then `~/.config/sdd-kit/projects/<owner>/<repo>.yml` from the `origin` remote. With none, the kit derives one (PR-only mode, GitHub from the remote, gate from `AGENTS.md`/`CLAUDE.md`) and offers to save it there, outside the repo. `scripts/project-config.sh` + `tests/project-config.sh`.

## 0.3.1

- The main marketplace keeps only local `./` sources again (claude.ai kept showing 0.2.0 and did not list `sdd-kit-design` with the `git-subdir` entries). The pinned third-party UI plugins move to `third-party/.claude-plugin/marketplace.json` (`sdd-kit-third-party`), for local Claude Code.
- Trigger eval results recorded in `docs/real-use.md`.

## 0.3.0

- Steps 3 to 11 in one release. Track `standard`: full groom, short plan with an approval hash, full review (reviewer, plus `silent-failure-hunter` and `pr-test-analyzer` agents under Apache-2.0, plus an independent validator), QA with evidence, plan-cycle. Retro with `scripts/calibration.py`. Upstream: Notion doc adapter, intake, discover, shape, decide (prd-critic), breakdown, outcome; copied (MIT) user-interview, research-synthesis, prd-writing, to-tickets, spec and glossary formats. Handoff and the owner check before push. Domain: `/sdd-kit:domain`, DDD skills, lint, `templates/ddd/` (CC-BY-SA-4.0). New plugin `sdd-kit-design` with `/sdd-kit-design:week` (page on claude.ai artifacts, marks in its db) and the calendar and artifacts adapters. Tracks `architecture` (RFC mode), `investigation`, `incident`. GitHub adapter REST-only mode for cloud sessions. Config: optional `qa: {start, url}`.

## 0.2.0

- Step 2: `/sdd-kit:flow` with tracks `trivial` and `fix`; stages groom (short), build, pr, review (light, clean-context subagent), ship (9a, `--prod` 9b), accept; calibration events. Copied and adapted (MIT): ponytail, tdd, grilling, verification-before-completion; debugging merges root-cause with systematic-debugging. Schemas ship inside the plugin. Starter trigger evals. PR-only mode (`tracker: none`): the pull request is the card; the kit uses it on itself (`.sdd-kit.yml`, `scripts/gate.sh`).

## 0.1.0

- Step 1: config schemas (`.sdd-kit.yml`, user config) with valid and invalid examples, adapter contract, Linear, GitHub and deploy adapters with conformance cases, NOTICE, CONTRIBUTING. `/sdd-kit:ping` removed.

## 0.0.1

- Step 0: distribution probe (`/sdd-kit:ping`), gitleaks in pre-push and CI.
