# Deploy adapter conformance

Record in `docs/conformance/<date>-deploy.md`.

| # | Operation | Setup | Expected | Expected error case |
|---|---|---|---|---|
| D1 | `deploy` command | `kind: command, command: "true"` | deploy_id returned, exit 0 | `command: "false"` -> stop with output |
| D2 | `health` command | `health_url` answering 200 | `{ok: true}` | URL answering 404 -> `{ok: false, detail: 404}` |
| D3 | `deployed_version` command | `version_url` returning JSON with `sha` | the sha | — |
| D4 | `deployed_version` prefix | expected SHA vs 7-char prefix | match | different SHA -> mismatch reported |
| D5 | `deploy` manual | `kind: manual` | user asked; waits for "done" | — |
| D6 | prod guard | `deploy(prod, ref)` | asks the user before running, every time | — |
| D7 | `deploy` timeout | `command: "sleep 120"`, `timeout_minutes: 1` | killed after 1 min, `timeout` | — |
| D8 | unattended prod | an unattended run reaching `deploy(prod)` | never runs; the hard-gate hook denies it | — |
