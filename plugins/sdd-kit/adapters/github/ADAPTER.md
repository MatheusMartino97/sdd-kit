# GitHub adapter (code)

- Tool: `gh` CLI (pin not required; needs `gh` >= 2.40). Run from the repo root.
- Auth: `gh auth status` must pass. `auth_failed` -> print `gh auth login` in a one-line `bash` block. In a cloud session the token comes from the session's GitHub connection.
- Repo: `gh repo view --json nameWithOwner -q .nameWithOwner` (REST-only mode: `{o}/{r}` from the `origin` remote).
- Never `--admin`, never bypass branch protection, never force-push a branch you do not own.
- `Comment.author` = the GitHub login.

| Operation | Command | Output mapping |
|---|---|---|
| `open_pr` | `find_pr_by_branch` first (open PR -> `update_pr` instead). `git push -u origin <branch>` then `gh pr create --head <branch> --base <merge.target or default_branch> --title <t> --body-file <f>` (body via file, never inline; `--draft` when draft) | `gh pr view <branch> --json number,url,headRefOid,headRefName,state,isDraft` -> PR |
| `update_pr` | `gh pr edit <n> --title/--body-file`; if `gh pr edit` errors on Projects classic, `gh api -X PATCH repos/{owner}/{repo}/pulls/<n> -f title=... -F body=@<f>` | PR |
| `find_pr_by_branch` | `gh pr list --head <branch> --state all --limit 1 --json number,url,headRefOid,headRefName,state,isDraft` (newest first) | `[]` -> null; else PR with `state` lowercased (`OPEN`/`CLOSED`/`MERGED`), `draft` = `isDraft` |
| `set_pr_draft` | true: `gh pr ready <n> --undo`; false: `gh pr ready <n>`. Read `isDraft` first; already there -> no-op | - |
| `close_pr` | `gh pr view <n> --json state`: `MERGED` -> `conflict`; `CLOSED` -> no-op; else `gh pr close <n>` | - |
| `default_branch` | `gh repo view --json defaultBranchRef -q .defaultBranchRef.name` | name |
| `whoami` | `gh api user --jq .login` | login |
| `actor_permission` | `gh api repos/{o}/{r}/collaborators/<login>/permission` | `role_name` when it is one of `admin`, `maintain`, `write`, `triage`, `read`; else `permission` (`admin`/`write`/`read`/`none`). HTTP 404 -> `none`. HTTP 403 (the session cannot read permissions) -> `none` for everyone but `whoami`; say so once |
| `pr_status` | `gh pr view <n> --json headRefOid,baseRefName,mergeable,mergeStateStatus,reviewDecision,statusCheckRollup` | `ci`: `red` if any conclusion in FAILURE, CANCELLED, TIMED_OUT, ACTION_REQUIRED, STARTUP_FAILURE or state ERROR/FAILURE; `pending` if any not completed; `green` if all completed and succeeded; empty rollup -> the No-CI check below (`none` or `pending`). Only checks whose commit is `headRefOid` count. `conflicts` = `mergeable == CONFLICTING`. `mergeable` = `MERGEABLE`. `reviews` = `reviewDecision` |
| `wait_ci` | CONTRACT CI wait. One background command (state its ETA = `minutes`), a loop: `pr_status`; head moved -> stop `conflict`; `green`/`red`/`none` -> print it and stop; past the deadline -> print `pending_timeout`; else `sleep <ci.poll_seconds>` | the printed word |
| `pr_comment` | `gh pr comment <n> --body-file <f>` (first line of `<f>`: `<!-- sdd-kit:note -->`, CONTRACT) | comment url -> id |
| `list_pr_comments` | `gh api repos/{owner}/{repo}/issues/<n>/comments --paginate` | `[{id, author: user.login, created_at, body}]` |
| `list_review_feedback` | `python3 <plugin root>/scripts/pr_follow.py list --repo <o>/<r> --pr <n>` (REST only: `pulls/<n>`, `issues/<n>/comments`, `pulls/<n>/comments`, `pulls/<n>/reviews`) | its JSON list, as is; exit 2 = GitHub did not answer |
| `merge_pr` | 1. `gh pr view <n> --json state,headRefOid,baseRefName,mergeCommit,isCrossRepository,headRefName`. `MERGED`: `headRefOid` = approved head -> return `mergeCommit.oid` (then the branch delete below; success); other head -> `conflict`. `baseRefName` != `merge.target` (when set) -> `conflict`. 2. Refuse with `ci_red` unless `pr_status.ci` is `green` or `none` and `head_sha` equals the approved SHA; refuse with `not_mergeable` on conflicts. 3. `gh pr merge <n> --<merge.method, default squash> --match-head-commit <head_sha>`. 4. Only when `isCrossRepository` is false, delete the remote head branch with `git push origin --delete <headRefName>` (a `remote ref does not exist` error is fine: the repo auto-deleted it). Never `--delete-branch`: it touches local refs and fails when a worktree has the branch checked out | `gh pr view <n> --json mergeCommit -q .mergeCommit.oid` -> merge_sha |
| `enqueue_merge` | Already merged -> as `merge_pr` step 1. Same guards as `merge_pr` step 2. `gh pr merge <n> --<method> --match-head-commit <head_sha>` (on a branch with a merge queue this enqueues). Then a background loop (ETA = `ci.wait_minutes`) every `ci.poll_seconds`: `gh pr view <n> --json state,mergeCommit`; `MERGED` -> merge_sha; not merged and `gh api graphql -f query='query{repository(owner:"<o>",name:"<r>"){pullRequest(number:<n>){isInMergeQueue}}}' --jq .data.repository.pullRequest.isInMergeQueue` false -> `ci_red` (dropped from the queue; show `pr_status`); deadline -> `pending_timeout`. Then the branch delete of `merge_pr` step 4 | merge_sha |

No-CI check (empty rollup), once per session per base branch: `ci: none` only when all hold: `gh api repos/{o}/{r}/actions/workflows --jq .total_count` is 0; `gh api repos/{o}/{r}/rules/branches/<base> --jq '[.[]|select(.type=="required_status_checks")]|length'` is 0; `gh api repos/{o}/{r}/branches/<base>/protection/required_status_checks` answers 404 (403 counts as "has CI"); `gh api repos/{o}/{r}/commits/<head>/status --jq .total_count` is 0. Otherwise `pending`.

`/security-review` needs `origin/HEAD`: if `git rev-parse origin/HEAD` fails, run `git remote set-head origin -a` first.

## REST-only mode (cloud sessions)

Detect once per session: `gh api graphql -f query='{viewer{login}}'` answers HTTP 403 (cloud sessions block GraphQL), or `gh auth status` fails while `gh api repos/{owner}/{repo}` succeeds. Then use only `gh api` (REST) and never `gh pr view|create|merge|ready|edit|comment|list` or `gh repo view` (all GraphQL). `code_host_auth` in this mode = `gh api repos/{owner}/{repo} --jq .full_name` exits 0. Repo not attached to the session (HTTP 403 on REST): stop and ask the user to attach the repository with write access.

| Operation | REST call | Output mapping |
|---|---|---|
| `open_pr` | `find_pr_by_branch` first. `git push -u origin <branch>`; `gh api repos/{o}/{r}/pulls -f title=<t> -f head=<branch> -f base=<merge.target or default_branch> -F body=@<f>` (draft: `-F draft=true`) | `{number, html_url, head.sha, head.ref, state, draft}` |
| `update_pr` | `gh api -X PATCH repos/{o}/{r}/pulls/<n> -f title=<t> -F body=@<f>` | PR |
| `find_pr_by_branch` | `gh api "repos/{o}/{r}/pulls?head=<o>:<branch>&state=all&sort=created&direction=desc&per_page=1"` | `[]` -> null; `state`: `merged_at` set -> `merged`, else `state` |
| `set_pr_draft` | `gh api -X POST repos/{o}/{r}/pulls/<n>/ccr/convert_to_draft` (true) / `.../ccr/ready_for_review` (false) (cloud proxy routes; plain REST has none). Read `draft` first; already there -> no-op | - |
| `close_pr` | `merged_at` set -> `conflict`; `state == closed` -> no-op; else `gh api -X PATCH repos/{o}/{r}/pulls/<n> -f state=closed` | - |
| `default_branch` | `gh api repos/{o}/{r} --jq .default_branch` | name |
| `whoami` | `gh api user --jq .login` | login |
| `actor_permission` | as above (already REST) | |
| `pr_status` | `gh api repos/{o}/{r}/pulls/<n>` (`head.sha`, `base.ref`, `mergeable`, `mergeable_state`) + `gh api repos/{o}/{r}/commits/<head.sha>/check-runs` + `.../commits/<head.sha>/status` | `ci` from check-runs `conclusion` (failure, cancelled, timed_out, action_required, startup_failure -> `red`; any `status != completed` -> `pending`; none -> No-CI check; else `green`) and combined status `state` (`failure`/`error` -> `red`, `pending` with contexts -> `pending`). `conflicts` = `mergeable == false && mergeable_state == dirty`. `mergeable` null: retry after 3 s, up to 3 times |
| `wait_ci` | as above, with the REST `pr_status` | |
| `pr_comment` | `gh api repos/{o}/{r}/issues/<n>/comments -F body=@<f>` | `id` |
| `list_pr_comments`, `list_review_feedback` | as above (already REST) | |
| `merge_pr` | `gh api repos/{o}/{r}/pulls/<n>`: `merged` true -> `head.sha` = approved head ? return `merge_commit_sha` : `conflict`. Same guards; `gh api -X PUT repos/{o}/{r}/pulls/<n>/merge -f merge_method=<merge.method, default squash> -f sha=<head_sha>`; then, when `head.repo.full_name == base.repo.full_name`, `gh api -X DELETE repos/{o}/{r}/git/refs/heads/<head.ref>` (404/422 = already deleted) | `sha` -> merge_sha |
| `enqueue_merge` | `capability_missing` (merge queues need GraphQL). Caller: `blocked: missing_requirement`, detail `merge queue needs a non-cloud session` | - |
