# PR-only adapter (card, `tracker: none`)

The pull request is the card. No tracker, no ticket is ever created anywhere. Requires the code adapter (`code_host`); every call below goes through it.

- Card id: `pr-<number>`; url: the PR url; title: the PR title; body: the PR body.
- Capabilities: none of `search`, `relations`, `labels`, `cycles`, `milestones`, `due_dates`, `attachments`, `share_readonly`. Use the fallbacks below.
- `kit_state`: newest `sdd-kit:event` block in the PR comments (CONTRACT). Tool state is the PR's own state and is only a projection.

## Birth of the card

- `trivial`: the card is born at `sdd-kit:pr`: `create_card` and `open_pr` are the same call. Post the held `flow` and `build` events right after.
- `fix` (and any track that needs a card before build): `create_card` = create the branch, add one empty commit `chore: open <title>` (`git commit --allow-empty`), push, `open_pr` as draft with the given body. Build then works on that branch; `open_pr` later becomes `update_pr`.

## Operations

| Operation | Implementation |
|---|---|
| `read_card` | `gh pr view <n> --json number,url,title,body,state,isDraft,mergedAt` -> Card; `tool_state` = projection below |
| `create_card` | see Birth of the card |
| `update_card` | `update_pr(body/title)` (GitHub adapter, REST fallback). `labels`, `assignee`, `priority`, `due`, `milestone`: `capability_missing`; record them only in the body if the user asks |
| `set_state` | Projection, applied through `gh`: `captured`, `ready`, `in_cycle`, `in_progress` -> draft (`gh pr ready <n> --undo`); `in_review`, `in_qa` -> ready for review (`gh pr ready <n>`); `delivered`, `accepted`, `released` -> merged (done by `ship`; never merge here); `canceled` -> `gh pr close <n>` after the user confirms; `blocked` -> no change. The event block is the truth |
| `comment` | `pr_comment` |
| `list_comments` | `list_pr_comments`, oldest first, local `marker` filter |
| `link` / `list_links` | fallback: a `<!-- sdd-kit:links -->` block at the end of the PR body, one line `<kind>: <url>` each; read it back from the body |
| `store_evidence` | `evidence: local` always: copy to `~/.local/share/sdd-kit/evidence/<repo>/<card>/`; post a text summary (no file, no screenshot of private data) as a PR comment |

A merged PR still takes comments, so events after the merge (`accept`, `ship --prod`) go on the same PR.

States in `.sdd-kit.yml` are not used in this mode (the schema rejects `states` and `tracker_scope` with `tracker: none`).
