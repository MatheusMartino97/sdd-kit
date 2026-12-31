# GitHub adapter conformance

Run by the maintainer before each minor version on a repo the maintainer owns (the kit's own repo counts: its PRs exercise every operation). Record in `docs/conformance/<date>-github.md`.

| # | Operation | Call | Expected | Expected error case |
|---|---|---|---|---|
| G1 | `open_pr` | a pushed branch with one commit | PR{number, url, head_sha = local HEAD} | branch not pushed -> pushed first |
| G2 | `pr_status` | G1 | `head_sha` = local HEAD; `ci` in green/pending/none | — |
| G3 | `pr_status` CI mapping | after checks finish | `ci` = green when every check on `head_sha` succeeded | a failed check -> `red` |
| G4 | `pr_comment` | G1, body with marker `sdd-kit:approved <sha>` | comment id | — |
| G5 | `list_pr_comments` | G1 | includes G4 body | — |
| G6 | `update_pr` | G1, new body | body changed | — |
| G7 | `merge_pr` refusal | G1 with an approved SHA different from head | `not_mergeable`/refusal, nothing merged | — |
| G8 | `merge_pr` | G1 with approved SHA = head, ci green | merge_sha = `mergeCommit.oid`; branch deleted | ci red -> `ci_red` |
| G9 | `find_pr_by_branch` | G1's branch; a branch with no PR | the G1 PR with `state: open`; null | — |
| G10 | `open_pr` again | G1's branch | no second PR: `update_pr` on G1 | — |
| G11 | `set_pr_draft` | G1 true, then false, then false again | draft, ready, no-op | — |
| G12 | `whoami` / `actor_permission` | session login; a login without access | login; `write` or higher; `none` | — |
| G13 | `wait_ci` right after a push | G1 just pushed, rollup empty | `pending` until checks register, then `green`/`red`; never `none` on a repo with workflows | a repo with no workflows -> `none` |
| G14 | `wait_ci` timeout | `minutes: 1` on a check that runs longer | `pending_timeout` | head moved during the wait -> `conflict` |
| G15 | `merge_pr` twice | G8, then `merge_pr` again with the same head | second call returns the same merge_sha, no error | same PR with another head -> `conflict` |
| G16 | `close_pr` | a scratch PR; then a merged PR | closed; `conflict`, nothing changed | — |
| G17 | `enqueue_merge` | a test repo whose target uses a merge queue | merge_sha after the queue merges | dropped from the queue -> `ci_red` |
| G18 | REST-only mode | in a cloud session: G1, G2, G9, G11, G13, G15 through the REST rows | same results; no GraphQL call | `enqueue_merge` -> `capability_missing` |
| G19 | forged event | a second account comments an event block on G1 with `state: accepted` | `events.py parse` lists it in `ignored`; kit_state unchanged | — |
| G20 | `list_review_feedback` | G1 with one conversation comment, one line comment, one review with `CHANGES_REQUESTED` and no text, and the G4 comment | the four, ids `issue:`, `line:`, `review:`; the line comment has `path` and `line`; only G4 has `kit: true` | an approval with no text is left out |
