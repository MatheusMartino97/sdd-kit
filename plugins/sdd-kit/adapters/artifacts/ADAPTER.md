# claude.ai artifacts adapter (page)

- Tool: the `claude-artifacts` MCP server (publish_files / publish_version, edit_version, declare_capabilities, db_get, db_list, db_write, get_artifact). Auth: the user's claude.ai account in this session; `auth_failed` -> tell the user to sign in to the desktop app.
- Read the server's `guide` topic `pages` once per session before the first publish.
- Visibility: an artifact starts private to its owner. The kit never shares or publishes it to anyone; sharing is the user's click on claude.ai.
- Marks (done/undone per card) live in the artifact's `db` capability, not in the HTML and not in browser storage: they survive republishing and are the same on every device (step 0 g, docs/step0.md).

## Declaration

`db: {rules: [{path: "", read: "owner", write: "owner"}]}` (only the owner reads or writes). Order: first publish, then `declare_capabilities`; later republishes keep it. A page without marks (the quality page of `flow`, 4b) declares nothing: `publish_page` skips `declare_capabilities`.

## Operations

| Operation | Implementation | Output |
|---|---|---|
| `publish_page` | write the HTML to a temp file outside the repo; `publish_files` with title and icon; then `declare_capabilities` as above | `{url, version, slug}`; store `slug` in the user config `week.page` |
| `update_page` | `get_artifact(slug)` for the live version; `publish_files` with `slug` and `base_version`. Conflict -> re-read and retry once | `{url, version}` |
| `read_page_state` | `db_list(slug, "marks")` | `{<card id>: {done: bool, at}}` |

The page reads and writes `marks/<card id>` documents through `claude.use("db")`; `<card id>` uses only `[a-z0-9-]` (lowercase the card id, replace other characters with `-`).
