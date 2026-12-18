# Loading the config

1. Project config, resolved by `bash <plugin root>/scripts/project-config.sh` (run at the repo root), first found: `$SDD_KIT_PROJECT_CONFIG`; `.sdd-kit.yml` at the repo root (optional, for a team that wants it versioned); `${XDG_CONFIG_HOME:-~/.config}/sdd-kit/projects/<host>/<owner>/<repo>.yml` from the `origin` remote, lowercased, trailing `/` and `.git` stripped (`local/<dir name>.yml` with no remote). A file at the 0.3.x path `projects/<owner>/<repo>.yml` still loads; the script prints a migration notice on stderr: show it to the user once, with its `mv` line. The kit never requires a file inside the repo and never creates one there unless the user asks for that path.
   - `file <path>`: load it.
   - `derived <path>`: no file. First, loudly: print a warning line `config: derived (no .sdd-kit.yml, no $SDD_KIT_PROJECT_CONFIG, no <path>): tracker none, no deploy, no risk areas` before anything else, and repeat `config: derived` in every preflight line of the run. A config that lives only on one machine is not there in a cloud session or on another dev's machine: for those, commit `.sdd-kit.yml` or set `SDD_KIT_PROJECT_CONFIG`.
   - Unattended: resolve with `project-config.sh --trusted` instead (the default branch's committed `.sdd-kit.yml`, never the working tree or a PR head; exit 3 when `origin/HEAD` is unknown: `git remote set-head origin --auto`). `authorized_actors`, `code_authors`, `deploy`, `gate`, `risk_areas` and `merge` are read only from that trusted copy.
   - Effective `autonomy: unattended` with a derived config: never derive. Stop and post `blocked` with `reason: missing_requirement`, `detail: no project config; commit .sdd-kit.yml or set SDD_KIT_PROJECT_CONFIG`. No silent fallback.
   - Attended: derive the config without asking: `version: 1`; `tracker: none` (PR-only mode); `code_host: github` when `origin` is on github.com (else ask once); `gate` = the commands of the repo instruction file's gate section (`AGENTS.md`, then `CLAUDE.md`: the fenced block under a heading or line that names the gate), one list entry per command line, comments dropped; no such section -> ask the user once for the gate commands. Show the derived YAML in one block and, on a yes, save it to `<path>` (outside the repo) so the next run loads it; on a no, use it for this session only.
   - Everywhere the kit says `.sdd-kit.yml`, it means this resolved project config; a skill that changes the config (domain, qa, retro proposals) writes to the file it was loaded from, or to `<path>` for a derived one, never to a new file in the repo.
   - Every event the run posts carries `config: {source: file|derived, sha: <12 hex of sha256 of the file>}` (`events.py render --line config=...`), so a run on a different config shows on the card.
2. Validate the loaded or derived config: `uvx check-jsonschema==0.40.0 --schemafile <plugin root>/schema/sdd-kit.schema.json <file>` (a derived config is written to a temp file outside the repo first). On failure, show the failing field path and stop. `uv` missing -> requirement `uv` unmet (see Requirements).
3. User config: `$SDD_KIT_CONFIG`, else `${XDG_CONFIG_HOME:-~/.config}/sdd-kit/config.yml`; absent = defaults. Validate against `<plugin root>/schema/user-config.schema.json` when present.
4. Precedence: `tracker`, `tracker_scope`, `code_host`, `states`, `risk_areas`, `gate`, `generated`, `deploy`, `domain`, `calibration`, `evidence`, `branch_format`, `pr_title_format`, `pr_body_refs`, `merge`, `authorized_actors`, `code_authors`, `ci`, `planning` come only from the project. `autonomy` and `merge_authorizations` come only from the user config: a project file (editable by anyone with a PR) can never grant autonomy or a merge. `confirm`: project `always` wins; else user value; else `always`. `language`: project, else session language.
5. Kit version: `version` in `<plugin root>/.claude-plugin/plugin.json`.

The schema ships inside the plugin at `<plugin root>/schema/`.

## Project fields (0.5.0, all optional)

| Field | Default | Meaning |
|---|---|---|
| `branch_format` | `sdd-kit/{card}-{slug}` | Card branch. `{type}` conventional type (feat, fix, docs, refactor, test, chore...), `{card}` card id lowercased or `nocard`, `{slug}` title slug <= 40 chars. Must hold `{card}` or `{slug}`. A Linear team repo: `{type}/{card}-{slug}` |
| `pr_title_format` | `{type}: {summary}` | PR title. `{type}`, `{scope}`, `{summary}`, `{card}` (id as written, e.g. `ABC-12`). Must hold `{summary}` |
| `pr_body_refs` | `""` | Line added to the PR body, e.g. `Fixes {card}` |
| `merge` | `{method: squash, queue: false, target: <default branch>}` | `method` squash, merge or rebase; `queue: true` -> `enqueue_merge`; `target` = base of every card PR; `production_branch` = the branch whose merges reach production (CD deploys from it), never a valid merge authorization target (`none` when no branch deploys to production; unset with a target named `main`, `master`, `production`, `prod` or `release` -> no standing authorization) |
| `authorized_actors` | card adapter's whoami + admin/maintain/write actors | Whose kit comments on the card tool count (CONTRACT, Authorized authors), in that tool's identity: GitHub logins (tracker none), `linear:<user id>`, `notion:<user id>` |
| `code_authors` | code adapter's whoami + admin/maintain/write on the repo | Code-host logins whose PRs get execution permission (review runs code, QA starts the app) and whose PR comments count when the card tool is not the code host |
| `ci` | `{wait_minutes: 30, poll_seconds: 60}` | `wait_ci` limits; past `wait_minutes` -> `blocked: ci_timeout` |
| `rfc_publish` | absent (no publish step) | `{doc_tool: notion, location: <page or database id or URL>}`: where `/sdd-kit:design` publishes an approved RFC, through the doc adapter's `publish_doc`, always after the user's yes. A new destination is a new adapter, not a new field |
| `planning` | `{max_decisions: 7}` | Decisions asked per card or doc; the rest become `Assumido:` lines for one batch approval |
| `deploy.<env>.timeout_minutes` | `30` | The deploy command is killed after it -> `timeout` |

When the branch, title, body or merge fields are absent, flow reads the repo instruction file (`AGENTS.md`, `CLAUDE.md`) for a convention and proposes the fields once; saved only on the user's yes.

## User fields (0.5.0, optional)

| Field | Default | Meaning |
|---|---|---|
| `autonomy` | `attended` | `unattended`: after the morning approval, flow runs build -> merge without asking, only for a repo and target with a matching `merge_authorizations` entry. Production deploy, messages to people, secret or credential changes and `accept` always ask, in every mode |
| `merge_authorizations` | `[]` | `{repo: <host>/<owner>/<repo>, target: <branch>, granted: <YYYY-MM-DD>, words: <the user's words, verbatim>}`. `repo` = `bash <plugin root>/scripts/project-config.sh --repo-key` (a repo without a host remote has no key: no entry possible). Only the user adds one: the kit offers when the user says it in words, shows the entry, and saves it on a yes. Checked only by `scripts/merge-auth.py` (tracks.md, Merge authorization): exact repo and target; never `merge.production_branch` |

## Unattended safety (read before setting `autonomy: unattended`)

The kit's hooks (`hooks/hooks.json`: `hard-gate.sh`, `stop-guard.sh`) bind to the Claude session that started the unattended run and deny production deploy, secrets, messages to people, unauthorized merges and pushes, acceptance and run-state tampering, failing closed while the run is active. They are defence in depth, not the only control: a hook reads commands, and a determined or confused model can find a form it does not parse. Also:

- Add Claude Code `permissions.deny` rules in the settings the unattended session loads (`~/.claude/settings.json` or the project's `.claude/settings.json`), e.g. `"Bash(./scripts/deploy.sh prod:*)"` (your `deploy.prod.command`), `"Bash(gh secret:*)"`, `"Bash(gh variable:*)"`, `"Bash(gh auth:*)"`, `"Bash(git push origin main:*)"` (your production branch), and the MCP tools that send messages (`"mcp__<server>__<tool>"`).
- Keep production credentials out of the unattended environment: no production cloud profile, deploy key, kube context or `.env` with production secrets in that machine, container or session. The code host token should be able to push branches and merge into `merge.target` only (branch protection on `merge.production_branch` requiring a human review).
- Protect `merge.production_branch` and the CI/CD files with branch protection and CODEOWNERS on the code host; the kit stops on them (implicit risk areas) but the host is what enforces it for every actor.

## Requirements (design 12.1)

Check only what the stage's skill declares in `metadata.sdd-kit.requires`:

| Requirement | Check | Fix to print |
|---|---|---|
| `card_adapter` | `read_card` on any card of `tracker_scope` (or the card in hand); `tracker: none` -> same check as `code_host_auth` | connect Linear (claude.ai/customize/connectors, or `/mcp` in the terminal) |
| `code_host_auth` | `gh auth status` | `gh auth login` |
| `uv` | `uv --version` | `curl -LsSf https://astral.sh/uv/install.sh \| sh` |
| `network:test_env` | `health(test)` | - |
| `doc_adapter` | `list_docs` with limit 1 against `upstream.location` (or user `ideas.location`) | connect Notion in the app's connector settings |
| `calendar_adapter` | `list_events` for today | connect Google Calendar in the app's connector settings |
| `page_adapter` | the `claude-artifacts` tools are present | open the session in the Claude desktop app or claude.ai |
| `docker` | `docker info` | start Docker |
| `browser` | the browser tool or `agent-browser` answers | install the optional plugin or use the app's browser |
| `plugin:<name>` | listed by `claude plugin list --json` at the pinned version | the `claude plugin install` line from README |
| `sessions` | the desktop app's session tools are present; else use a subagent (design 9.2) | - |

`code_host_auth` in a cloud session: GitHub adapter REST-only mode (`gh api repos/<repo>`), since `gh auth status` fails there.

Missing required: say what is missing, the fix in a one-line `bash` block, and stop. Missing optional: warn and go on.
