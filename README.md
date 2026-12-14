# sdd-kit

A Claude Code plugin marketplace for spec-driven development. It covers the whole lifecycle, from a raw request to a released card, and scales the ceremony to each card's size and risk: a typo fix takes the `trivial` track, a contract change takes `architecture`.

Status: 0.3.2, every step of `docs/design.md` section 16 built; what each step still needs from real use is in `docs/real-use.md`. No contract guarantee before 1.0.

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
| `/sdd-kit:plan-cycle`, `/sdd-kit:retro`, `/sdd-kit-design:week` | cadence |
| `/sdd-kit:intake`, `discover`, `shape`, `decide`, `breakdown`, `outcome` | upstream, from a raw request to ready cards (doc tool: Notion) |
| `/sdd-kit:investigate`, `/sdd-kit:incident`, `/sdd-kit:handoff`, `/sdd-kit:domain` | special tracks, branch ownership, DDD artifacts |

Nothing has to be added to a repo. With no config, the kit runs in PR-only mode (`tracker: none`: the pull request is the card), takes the gate from the repo's `AGENTS.md` or `CLAUDE.md`, and offers to save that config to `~/.config/sdd-kit/projects/<owner>/<repo>.yml`, outside the repo. A team that wants the config versioned can put a `.sdd-kit.yml` at the repo root instead (schema in `schema/`); `$SDD_KIT_PROJECT_CONFIG` points to any other file.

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
