# sdd-kit

A Claude Code plugin marketplace for spec-driven development. It covers the whole lifecycle, from a raw request to a released card, and scales the ceremony to each card's size and risk: a typo fix takes the `trivial` track, a contract change takes `architecture`.

Status: pre-1.0, built in the order of `docs/design.md` section 16. No contract guarantee before 1.0.

## Install

```bash
claude plugin marketplace add MatheusMartino97/sdd-kit
```

```bash
claude plugin install sdd-kit@sdd-kit-marketplace
```

## Plugins

| Plugin | What it holds |
|---|---|
| `sdd-kit` | Lifecycle stages and flow tools; entry point `/sdd-kit:flow <card>` |
| `sdd-kit-design` | Interface tools (later step) |

## Licenses

MIT, except files marked Apache-2.0 or CC-BY-SA-4.0 in their SPDX header. Full texts in `LICENSES/`, third-party sources in `NOTICE`.

## Contributing

Enable the secret scanner hook once per clone (it needs gitleaks 8.30.1):

```bash
git config core.hooksPath .githooks
```
