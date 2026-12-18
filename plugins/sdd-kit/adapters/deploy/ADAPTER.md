# Deploy adapter

Selected per environment by `deploy.<env>.kind` in `.sdd-kit.yml`. No `deploy.<env>` -> `{kind: manual}`.

Never deploy to `prod` without the user's explicit yes in this session, for this SHA, in every track; an unattended run never calls `deploy(prod)`: the hard-gate hook denies `deploy.prod.command` in any shell form, including the `timeout ... bash -c` wrapper below, and deploy-to-prod shapes. That hook is defence in depth: production credentials must not be present in an unattended environment at all (config.md, Unattended safety). Never change a secret or credential.

## kind: command

| Operation | How |
|---|---|
| `deploy(env, ref)` | Show the command and ref; for `prod`, ask first. Run `SDD_KIT_REF=<ref> timeout --kill-after=30s <deploy.<env>.timeout_minutes, default 30>m bash -c '<deploy.<env>.command>'` at the repo root (`gtimeout` on macOS; neither present -> attended: warn and run without a limit; unattended: `blocked: missing_requirement`). Exit 0 -> `deploy_id` = `<env>-<ref short>-<unix time>`; exit 124 or 137 -> `timeout`; other non-zero -> stop and show the last 40 lines |
| `health(env)` | `curl -sS -o /dev/null -w '%{http_code}' --max-time 10 <health_url>`; 2xx -> `{ok: true}`; else `{ok: false, detail: <code or curl error>}`. Retry every 15 s up to 5 min after a deploy |
| `deployed_version(env)` | `curl -sS --max-time 10 <version_url>`; plain text -> trimmed body; JSON -> first of `sha`, `commit`, `version`, `git_sha`. Accept a prefix match of >= 7 chars against the expected SHA |

No `health_url`/`version_url`: fall back to the `manual` rule for that operation.

## kind: manual

| Operation | How |
|---|---|
| `deploy(env, ref)` | Tell the user: deploy `<ref>` to `<env>`, and wait for "done". Unattended: never wait; `blocked: needs_decision` |
| `health(env)` | `health_url` set -> as `command`; else ask the user "is `<env>` healthy?" |
| `deployed_version(env)` | `version_url` set -> as `command`; else ask the user for the deployed SHA |

## No environment at all

A repo whose output is the merge itself (library, docs, plugin): set `deploy.test` and `deploy.prod` to `{kind: command, command: "true"}` with `version_url` pointing at the default branch head, or leave them `manual` and answer with the merge SHA. The hook does not match a no-op prod command (`true`, `:`), so ordinary `true` commands keep working; the production boundary of such a repo is the merge into `merge.production_branch` (set it, or `none`).
