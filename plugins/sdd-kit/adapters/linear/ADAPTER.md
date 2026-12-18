# Linear adapter (card)

- Tool: the Linear MCP connector. Tool names end in the suffixes below (`*__get_issue` etc.); the prefix varies by install.
- Auth: connector OAuth. `auth_failed` -> tell the user: connect Linear at claude.ai/customize/connectors (cloud and desktop), or run `/mcp` and authenticate `linear` (terminal).
- Scope: `tracker_scope` from `.sdd-kit.yml` = team key, name or id. Create cards only in that team.
- Capabilities: `search`, `relations`, `labels`, `cycles`, `milestones`, `due_dates`, `attachments`. Not: `share_readonly`.
- Never mention or assign another person unless the user asked in this session: an `@mention` or `<user ... notify />` is a message to a real person.
- `Comment.author` = `linear:<user id>` (the comment's `user.id`; never the name or e-mail). Linear stores Markdown and may escape `_` or turn the HTML marker into text: `events.py` undoes both; never re-type a block by hand to "fix" it.

| Operation | Call | Notes |
|---|---|---|
| `read_card` | `get_issue(id, fields=[id,title,description,url,status,statusType,labels,assignee,priority,dueDate,cycleId,projectMilestone,team])` | `tool_state` = `status`. `kit_state` per CONTRACT (needs `list_comments`). Not found -> `not_found` |
| `create_card` | `save_issue(team=<tracker_scope>, title, description=body, labels?, parentId=parent?)` | Returns the identifier (`ENG-123`) and url. New card state: map `captured` (collapses to `ready`) and pass it as `state` |
| `update_card` | `save_issue(id, ...)` | `body` -> `description`; prefer `patch` for partial edits; `labels` replace, so pass `addLabels`/`removeLabels` for a single change |
| `set_state` | `save_issue(id, state=<states[kit_state] after collapse>)`; `blocked` -> keep the status, `ensure_label(blocked)`, `update_card(addLabels=[blocked])`; leaving `blocked` -> `removeLabels=[blocked]` | Before writing, `list_issue_statuses(team)` once per session; a mapped name absent from the team -> `state_unmapped` |
| `comment` | `save_comment(issueId=id, body)` | Top-level thread. Never pass `id` (never edits). Body = `events.py render` output, verbatim |
| `whoami` | `whoami` tool (viewer) | `linear:<viewer id>` |
| `actor_permission` | `list_users(team=<tracker_scope>)`, then the user's `admin` / `guest` fields: listed and `admin` -> `admin`; listed -> `write`; `guest` -> `read`; not listed -> `none` | The default authorized set thus = the viewer + members of the scope team |
| `ensure_label` | `list_issue_labels(team=<tracker_scope>, name)`; present -> `exists`. Absent: attended -> ask, then `create_issue_label(team, name)` -> `created`; unattended -> `capability_missing` | Kit labels only: `blocked`, `sdd-kit:<track>` |
| `list_comments` | `list_comments(issueId=id, orderBy=createdAt, limit=250)` | Page with `cursor` until `hasNextPage` is false. `marker` filter is local: keep comments whose body contains the marker. Sort oldest first. Map to `Comment[]` (`author` as above) and feed `events.py parse` |
| `link` | `save_issue(id=from, parentId=to)` for `parent`; `blocks=[to]`; `relatedTo=[to]`; `duplicateOf=to` | Append-only |
| `list_links` | `get_issue(id, includeRelations=true, fields=[relations,parentId])` plus `list_issues(parentId=id)` for children | Map to `Link[]` |
| `search_cards` | `list_issues(team=<tracker_scope>, query=<text>, limit=50)` | CardRef[]; kit_state needs `list_comments` per card only when asked |
| `list_cards` | `list_issues(team, state=<states[s]> per kit state, assignee="me"?, cycle?, label?, updatedAt>=since?)` | Collapsed states (e.g. `delivered`->`in_review`): fetch the tool state, then filter by each card's newest event |
| `set_cycle` | `save_issue(id, cycle=<cycle id or name>)`; null -> `cycle=null` | `list_cycles(team)` once to resolve `current` |
| `create_milestone` | `save_milestone(project=<scope>, name, targetDate?)` | Returns the id; cards get `projectMilestone` via `update_card(milestone)` |
| `store_evidence` | `prepare_attachment_upload(issue, filename, contentType, size)` -> `curl -X PUT --data-binary @file` with every returned header verbatim within 60 s -> `create_attachment_from_upload(issue, assetUrl, title)` | `evidence: local` -> copy to `~/.local/share/sdd-kit/evidence/<repo>/<card>/` instead and return the path |

Labels used by the kit: `blocked`, `aguarda-aprovacao` (a card waits on an approval outside the card flow, card-template Pending external approval), `sdd-kit:<track>` (optional, for filtering), always through `ensure_label`.
