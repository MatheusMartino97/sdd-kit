# PR-only adapter (card, `tracker: none`)

The pull request is the card. No tracker, no ticket is ever created anywhere. Requires the code adapter (`code_host`); every call below goes through it.

- Card id: `pr-<number>`; url: the PR url; title: the PR title; body: the PR body.
- Capabilities: none of `search`, `relations`, `labels`, `cycles`, `milestones`, `due_dates`, `attachments`, `share_readonly`. Use the fallbacks below.
- `kit_state`: `events.py` over the PR comments, authorized authors only (CONTRACT). Tool state is the PR's own state and is only a projection.
- `whoami`, `actor_permission`, and every PR operation (`find_pr_by_branch`, `set_pr_draft`, `close_pr`, `wait_ci`, `merge_pr`, `enqueue_merge`) are the code adapter's.

## Birth of the card

- `trivial`: the card is born at `sdd-kit:pr`: `create_card` and `open_pr` are the same call. Post the held `flow` and `build` events right after.
- `fix` (and any track that needs a card before build): `create_card` = branch from `branch_format` (default `sdd-kit/{card}-{slug}`; `{card}` = `nocard`, since the PR number does not exist yet) cut from `merge.target` (default `default_branch`); `find_pr_by_branch` first (an existing PR for that branch is the card: return it, never a second PR); one empty commit `chore: open <title>` (`git commit --allow-empty`), push, `open_pr` as draft. That PR's head branch is the card's branch: `sdd-kit:build` checks it out and never creates another; `sdd-kit:pr` calls `update_pr`, never `open_pr`.

## Card section of the PR body

The card's own text (the sections of `reference/card-template.md`, in its order: `## Problema` through `## Dependências`, then the `Trilha:` and `Fonte:` lines) lives between `<!-- sdd-kit:card -->` and `<!-- /sdd-kit:card -->` at the top of the PR body. `read_card.body` = that section only. `update_card(body)` rewrites only that section. `sdd-kit:pr` writes its sections below it and never touches it.

## Operations

| Operation | Implementation |
|---|---|
| `read_card` | `gh pr view <n> --json number,url,title,body,state,isDraft,mergedAt` -> Card; `tool_state` = projection below In REST-only mode (GitHub adapter): `gh api repos/{o}/{r}/pulls/<n>` (`draft`, `merged_at`, `state`); every `gh pr ...` call in this file maps to its REST row there |
| `create_card` | see Birth of the card |
| `update_card` | `update_pr(body/title)` (GitHub adapter, REST fallback). `labels`, `assignee`, `priority`, `due`, `milestone`: `capability_missing`; record them only in the body if the user asks |
| `set_state` | On a merged or closed PR: no-op (the event block carries the state). Otherwise a projection: `captured`, `ready`, `in_cycle`, `planned`, `in_progress` -> `set_pr_draft(true)`; `in_review`, `in_qa` -> no change (the PR stays a draft; only flow calls `set_pr_draft(pr, false)`, when review, QA and CI are green on the same head); `delivered`, `accepted`, `released` -> merged (done by `ship`; never merge here); `canceled` -> `close_pr` after the user confirms (unattended: never; `blocked: needs_decision`); `blocked` -> no change. The event block is the truth |
| `list_cards` | `gh pr list --state all --limit 200 --json number,url,title,body,isDraft,state,mergedAt` (REST-only mode: `gh api --paginate "repos/{o}/{r}/pulls?state=all&per_page=100"`); keep PRs whose body has `<!-- sdd-kit:card -->`; kit_state from each PR's newest event; `since` on the newest event time; `cycle` filter = `Ciclo: <date>` line in the card section; `assignee`/`label` filters: `capability_missing` |
| `search_cards` | `capability_missing` -> fallback `list_cards` + local text filter on title and card section |
| `set_cycle` | `capability_missing` -> `plan-cycle` writes `Ciclo: <date>` in the card section via `update_card` |
| `create_milestone` | `capability_missing` -> a `Marco: <name>` line in the card section |
| `ensure_label` | `capability_missing` (no labels in this mode): the `blocked` event is the only mark |
| `comment` | `pr_comment` |
| `list_comments` | `list_pr_comments`, oldest first, local `marker` filter |
| `link` / `list_links` | fallback: a `<!-- sdd-kit:links -->` block at the end of the PR body, one line `<kind>: <url>` each; read it back from the body |
| `store_evidence` | `evidence` is `local` in this mode (default `local`; the schema rejects `card_attachment`): copy to `~/.local/share/sdd-kit/evidence/<repo>/<card>/`; post a text summary (no file, no screenshot of private data) as a PR comment |

A merged PR still takes comments, so events after the merge (`accept`, `ship --prod`) go on the same PR.

## Rework after merge

Accept rejected, or a bug found in the test environment or after release: the original PR stays merged. Append the event on it (`state: in_progress` before release, with `outcome`; after release the state stays `released`). The rework is a new card: a new draft PR born as above, whose links block has `relates: <original PR url>`; the original PR gets a comment with the new PR url (design 4.6).

States in `.sdd-kit.yml` are not used in this mode (the schema rejects `states` and `tracker_scope` with `tracker: none`).
