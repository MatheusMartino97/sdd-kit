# Changelog

## 0.2.0

- Step 2: `/sdd-kit:flow` with tracks `trivial` and `fix`; stages groom (short), build, pr, review (light, clean-context subagent), ship (9a, `--prod` 9b), accept; calibration events. Copied and adapted (MIT): ponytail, tdd, grilling, verification-before-completion; debugging merges root-cause with systematic-debugging. Schemas ship inside the plugin. Starter trigger evals. PR-only mode (`tracker: none`): the pull request is the card; the kit uses it on itself (`.sdd-kit.yml`, `scripts/gate.sh`).

## 0.1.0

- Step 1: config schemas (`.sdd-kit.yml`, user config) with valid and invalid examples, adapter contract, Linear, GitHub and deploy adapters with conformance cases, NOTICE, CONTRIBUTING. `/sdd-kit:ping` removed.

## 0.0.1

- Step 0: distribution probe (`/sdd-kit:ping`), gitleaks in pre-push and CI.
