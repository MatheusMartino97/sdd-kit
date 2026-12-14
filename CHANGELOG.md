# Changelog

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
