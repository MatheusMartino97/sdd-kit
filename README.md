# sdd-kit

A Claude Code plugin marketplace for spec-driven development. It covers the whole lifecycle, from a raw request to a released card, and scales the ceremony to each card's size and risk: a typo fix takes the `trivial` track, a contract change takes `architecture`.

Status: 0.7.0, every step of `docs/design.md` section 16 built, plus unattended mode and agent-ready cards; what each step and the later features still need from real use is in `docs/real-use.md`. No contract guarantee before 1.0.

## Install

```bash
claude plugin marketplace add MatheusMartino97/sdd-kit
```

```bash
claude plugin install sdd-kit@sdd-kit-marketplace
```

Optional, for the weekly plan page and UI work:

```bash
claude plugin install sdd-kit-design@sdd-kit-marketplace
```

Optional third-party UI plugins (`frontend-design`, `astryx` v0.7.24, `hallmark`), pinned to the commit the kit read (`docs/vendor-review/`), live in a separate marketplace so the main one keeps only local sources (claude.ai): `claude plugin marketplace add <this repo>/third-party`, then for example `claude plugin install astryx@sdd-kit-third-party`.

Cloud sessions (claude.ai/code): add the marketplace `MatheusMartino97/sdd-kit` at claude.ai/customize (Plugins, Add marketplace), install the plugins there, then open a new session; a session only loads plugins installed before it started. In the cloud the GitHub adapter runs in REST-only mode and the repository must be attached to the session with write access.

## Commands

| Command | Stage |
|---|---|
| `/sdd-kit:flow <card>` | routes a card through its track: `trivial`, `fix`, `standard`, `architecture`, `investigation`, `incident` |
| `/sdd-kit:groom`, `design`, `build`, `pr`, `review`, `qa`, `ship [--prod]`, `accept` | downstream stages, also runnable alone |
| `/sdd-kit:follow <card>` | follows the card's PR from draft to merge or close: judges each round of comments as wrong, structural or local, fixes only the local ones and calls you for the rest |
| `/sdd-kit:retro pr <n>` | short retro of one merged PR, written outside the repo; `ship` and `follow` start it |
| `/sdd-kit:plan-cycle`, `/sdd-kit:retro`, `/sdd-kit-design:week` | cadence |
| `/sdd-kit:intake`, `discover`, `shape`, `decide`, `breakdown`, `outcome` | upstream, from a raw request to ready cards (doc tool: Notion) |
| `/sdd-kit:investigate`, `/sdd-kit:incident`, `/sdd-kit:handoff`, `/sdd-kit:domain` | special tracks, branch ownership, DDD artifacts |
| `/sdd-kit:flow --unattended [card ...]` | runs your `planned` cards from build to merge without asking (below) |
| `/sdd-kit:goldfish <preset> <file>` | fresh-context review of a card, plan, RFC, breakdown or PRD (presets `card`, `plan`, `rfc`, `breakdown`, `prd`) |
| `/sdd-kit:status [--digest]` | one table of your cards (track, state, owner, PR and CI, blocked reason, next command); `--digest` lists blocked cards with the one decision each needs |

Nothing has to be added to a repo. With no config, the kit runs in PR-only mode (`tracker: none`: the pull request is the card), takes the gate from the repo's `AGENTS.md` or `CLAUDE.md`, and offers to save that config to `~/.config/sdd-kit/projects/<host>/<owner>/<repo>.yml` (for example `projects/github.com/<owner>/<repo>.yml`), outside the repo; a file at the 0.3.x path `projects/<owner>/<repo>.yml` still loads, with a notice to move it. A team that wants the config versioned can put a `.sdd-kit.yml` at the repo root instead (schema in `schema/`); `$SDD_KIT_PROJECT_CONFIG` points to any other file.

## Unattended mode

Plan in the morning, let the agent deliver: groom and design leave each card `planned` (card checked by `ready-check`, plan by `plan-check` and a goldfish review, then approved), and `/sdd-kit:flow --unattended` takes it through build, PR, review, CI and merge.
Enable it in the user config (`~/.config/sdd-kit/config.yml`): `autonomy: unattended` plus one `merge_authorizations` entry per repo and target branch, `{repo: <host>/<owner>/<repo>, target: <branch>, granted: <date>, words: "<your words>"}`; the kit offers to write it when you say it, and shows it first.
It needs a project config file (a derived one is refused), and it follows the repo's branch, PR title and merge conventions (`branch_format`, `pr_title_format`, `pr_body_refs`, `merge`).
Always human, in every mode: production deploy, any message to a real person, secret or credential changes, and acceptance; hooks deny them, they are not only prompt rules.
Every stop becomes a `blocked` event with a reason code on the card; read them in the morning with `/sdd-kit:status --digest`.
The hooks are a second line, not the only one: before the first unattended run, add Claude Code `permissions.deny` rules for production deploy and secrets, keep production credentials out of that environment, and set `merge.production_branch` (`plugins/sdd-kit/reference/config.md`, "Unattended safety").

## Plugins

| Plugin | What it holds |
|---|---|
| `sdd-kit` | Lifecycle stages and flow tools; entry point `/sdd-kit:flow <card>` |
| `sdd-kit-design` | The weekly plan page (`/sdd-kit-design:week`) and UI build guidance; depends on `sdd-kit` |

## Licenses

MIT, except files marked Apache-2.0 or CC-BY-SA-4.0 in their SPDX header. Full texts in `LICENSES/`, third-party sources in `NOTICE`.

## Contributing

Enable the secret scanner hook once per clone (it needs gitleaks 8.30.1):

```bash
git config core.hooksPath .githooks
```
