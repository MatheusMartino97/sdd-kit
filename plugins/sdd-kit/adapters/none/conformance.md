# PR-only adapter conformance

Run by the maintainer before each minor version, on a test repo the maintainer owns (the kit's own repo counts), once with the `gh` CLI and once in a cloud session (REST-only mode). Record in `docs/conformance/<date>-none.md` (operation, input, observed output, pass/fail).

| # | Operation | Call | Expected | Expected error case |
|---|---|---|---|---|
| P1 | `create_card` | title `sdd-kit conformance <date>`, track `fix` | branch per `branch_format`, one empty commit, draft PR with the `<!-- sdd-kit:card -->` section; CardRef `pr-<n>` | — |
| P2 | `create_card` again | same title | the P1 PR returned (`find_pr_by_branch`), no second PR | — |
| P3 | `read_card` | `pr-<n>` | body = card section only | `pr-0` -> `not_found` |
| P4 | `update_card` | new card section | only the card section changed | — |
| P5 | `comment` + `list_comments` | an `events.py render` block | the block back verbatim, oldest first | — |
| P6 | kit_state | `events.py parse` with `--authorized <whoami>` | the P5 state | a block from another account -> `ignored` |
| P7 | `set_state` | `planned`, then `in_review`, then `in_progress` | draft, ready, draft | — |
| P8 | `set_state` blocked | `blocked` | PR unchanged; `ensure_label` -> `capability_missing` | — |
| P9 | `list_cards` | `state: [planned]` | P1 listed | — |
| P10 | `link` / `list_links` | P1 relates another PR | `<!-- sdd-kit:links -->` block with `relates: <url>` | — |
| P11 | `store_evidence` | a 1 KB text file | local copy path; a text summary comment | — |
| P12 | `set_state` canceled | P1, user says yes | `close_pr`; closed | unattended -> not closed, `blocked: needs_decision` |
