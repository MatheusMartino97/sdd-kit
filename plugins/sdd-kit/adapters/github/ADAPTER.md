# GitHub adapter (code)

- Tool: `gh` CLI (pin not required; needs `gh` >= 2.40). Run from the repo root.
- Auth: `gh auth status` must pass. `auth_failed` -> print `gh auth login` in a one-line `bash` block. In a cloud session the token comes from the session's GitHub connection.
- Repo: `gh repo view --json nameWithOwner -q .nameWithOwner`.
- Never `--admin`, never bypass branch protection, never force-push a branch you do not own.

| Operation | Command | Output mapping |
|---|---|---|
| `open_pr` | `git push -u origin <branch>` then `gh pr create --head <branch> --title <t> --body-file <f>` (body via file, never inline) | `gh pr view <branch> --json number,url,headRefOid` -> `{number, url, head_sha: headRefOid}` |
| `update_pr` | `gh pr edit <n> --title/--body-file`; if `gh pr edit` errors on Projects classic, `gh api -X PATCH repos/{owner}/{repo}/pulls/<n> -f title=... -F body=@<f>` | PR |
| `pr_status` | `gh pr view <n> --json headRefOid,mergeable,mergeStateStatus,reviewDecision,statusCheckRollup` | `ci`: `none` if rollup empty; `red` if any conclusion in FAILURE, CANCELLED, TIMED_OUT, ACTION_REQUIRED, STARTUP_FAILURE or state ERROR/FAILURE; `pending` if any not completed; else `green`. Only checks whose commit is `headRefOid` count. `conflicts` = `mergeable == CONFLICTING`. `mergeable` = `MERGEABLE`. `reviews` = `reviewDecision` |
| `pr_comment` | `gh pr comment <n> --body-file <f>` | comment url -> id |
| `list_pr_comments` | `gh api repos/{owner}/{repo}/issues/<n>/comments --paginate` | `[{id, user.login, created_at, body}]` |
| `merge_pr` | Refuse with `ci_red` unless `pr_status.ci` is `green` or `none` and `head_sha` equals the approved SHA; refuse with `not_mergeable` on conflicts. Then `gh pr merge <n> --squash --match-head-commit <head_sha>` and, only when `gh pr view <n> --json isCrossRepository` is false, delete the remote head branch with `git push origin --delete <headRefName>` (a `remote ref does not exist` error is fine: the repo auto-deleted it). Never `--delete-branch`: it touches local refs and fails when a worktree has the branch checked out | `gh pr view <n> --json mergeCommit -q .mergeCommit.oid` -> merge_sha |

`/security-review` needs `origin/HEAD`: if `git rev-parse origin/HEAD` fails, run `git remote set-head origin -a` first.
