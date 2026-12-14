# Loading the config

1. Project config: `.sdd-kit.yml` at the repo root (`git rev-parse --show-toplevel`). Missing: offer to create it by asking for each required field (`version`, `tracker`, `code_host`, `gate`; with `tracker: linear` also `tracker_scope` and `states`). `tracker: none` = PR-only mode, no tracker at all; list the tracker's states (`list_issue_statuses` for Linear) so the user picks names; write the file only after the user confirms its content.
2. Validate: `uvx check-jsonschema==0.40.0 --schemafile <plugin root>/schema/sdd-kit.schema.json .sdd-kit.yml`. On failure, show the failing field path and stop. `uv` missing -> requirement `uv` unmet (see Requirements).
3. User config: `$SDD_KIT_CONFIG`, else `${XDG_CONFIG_HOME:-~/.config}/sdd-kit/config.yml`; absent = defaults. Validate against `<plugin root>/schema/user-config.schema.json` when present.
4. Precedence: `tracker`, `tracker_scope`, `code_host`, `states`, `risk_areas`, `gate`, `generated`, `deploy`, `domain`, `calibration`, `evidence` come only from the project. `confirm`: project `always` wins; else user value; else `always`. `language`: project, else session language.
5. Kit version: `version` in `<plugin root>/.claude-plugin/plugin.json`.

The schema ships inside the plugin at `<plugin root>/schema/`.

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
