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
