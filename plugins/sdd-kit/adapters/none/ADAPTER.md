# PR-only adapter (card, `tracker: none`)

The pull request is the card. No tracker, no ticket is ever created anywhere. Requires the code adapter (`code_host`); every call below goes through it.

- Card id: `pr-<number>`; url: the PR url; title: the PR title; body: the PR body.
- Capabilities: none of `search`, `relations`, `labels`, `cycles`, `milestones`, `due_dates`, `attachments`, `share_readonly`. Use the fallbacks below.
- `kit_state`: newest `sdd-kit:event` block in the PR comments (CONTRACT). Tool state is the PR's own state and is only a projection.

## Birth of the card

- `trivial`: the card is born at `sdd-kit:pr`: `create_card` and `open_pr` are the same call. Post the held `flow` and `build` events right after.
- `fix` (and any track that needs a card before build): `create_card` = create branch `sdd-kit/<slug of title, <= 40 chars>` from the default branch, one empty commit `chore: open <title>` (`git commit --allow-empty`), push, `open_pr` as draft. That PR's head branch is the card's branch: `sdd-kit:build` checks it out and never creates another; `sdd-kit:pr` calls `update_pr`, never `open_pr`.

## Card section of the PR body

The card's own text (description, groom sections: Reprodução, Resultado esperado/atual, Critério de aceite, Fora de escopo) lives between `<!-- sdd-kit:card -->` and `<!-- /sdd-kit:card -->` at the top of the PR body. `read_card.body` = that section only. `update_card(body)` rewrites only that section. `sdd-kit:pr` writes its sections below it and never touches it.

## Operations

| Operation | Implementation |
|---|---|
| `read_card` | `gh pr view <n> --json number,url,title,body,state,isDraft,mergedAt` -> Card; `tool_state` = projection below In REST-only mode (GitHub adapter): `gh api repos/{o}/{r}/pulls/<n>` (`draft`, `merged_at`, `state`); every `gh pr ...` call in this file maps to its REST row there |
| `create_card` | see Birth of the card |
| `update_card` | `update_pr(body/title)` (GitHub adapter, REST fallback). `labels`, `assignee`, `priority`, `due`, `milestone`: `capability_missing`; record them only in the body if the user asks |
| `set_state` | On a merged or closed PR: no-op (the event block carries the state). Otherwise a projection, applied through `gh`: `captured`, `ready`, `in_cycle`, `in_progress` -> draft (`gh pr ready <n> --undo`); `in_review`, `in_qa` -> ready for review (`gh pr ready <n>`); `delivered`, `accepted`, `released` -> merged (done by `ship`; never merge here); `canceled` -> `gh pr close <n>` after the user confirms; `blocked` -> no change. The event block is the truth |
| `list_cards` | `gh pr list --state all --limit 200 --json number,url,title,body,isDraft,state,mergedAt` (REST-only mode: `gh api repos/{o}/{r}/pulls?state=all&per_page=100`); keep PRs whose body has `<!-- sdd-kit:card -->`; kit_state from each PR's newest event; `since` on the newest event time; `cycle` filter = `Ciclo: <date>` line in the card section; `assignee`/`label` filters: `capability_missing` |
| `search_cards` | `capability_missing` -> fallback `list_cards` + local text filter on title and card section |
| `set_cycle` | `capability_missing` -> `plan-cycle` writes `Ciclo: <date>` in the card section via `update_card` |
| `create_milestone` | `capability_missing` -> a `Marco: <name>` line in the card section |
| `comment` | `pr_comment` |
| `list_comments` | `list_pr_comments`, oldest first, local `marker` filter |
| `link` / `list_links` | fallback: a `<!-- sdd-kit:links -->` block at the end of the PR body, one line `<kind>: <url>` each; read it back from the body |
| `store_evidence` | `evidence` is `local` in this mode (default `local`; the schema rejects `card_attachment`): copy to `~/.local/share/sdd-kit/evidence/<repo>/<card>/`; post a text summary (no file, no screenshot of private data) as a PR comment |

A merged PR still takes comments, so events after the merge (`accept`, `ship --prod`) go on the same PR.

## Rework after merge

Accept rejected, or a bug found in the test environment or after release: the original PR stays merged. Append the event on it (`state: in_progress` before release, with `outcome`; after release the state stays `released`). The rework is a new card: a new draft PR born as above, whose links block has `relates: <original PR url>`; the original PR gets a comment with the new PR url (design 4.6).

States in `.sdd-kit.yml` are not used in this mode (the schema rejects `states` and `tracker_scope` with `tracker: none`).
