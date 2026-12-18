# Linear adapter conformance

Run by the maintainer before each minor version, in a test team the maintainer owns. Record each run in `docs/conformance/<date>-linear.md` (operation, input, observed output, pass/fail). Never run against a team with other people's cards without asking.

| # | Operation | Call | Expected | Expected error case |
|---|---|---|---|---|
| L1 | `create_card` | title `sdd-kit conformance <date>`, body `probe`, no labels | CardRef with identifier `<TEAM>-<n>`, url, kit_state `captured` | team not in scope -> stop (`not_found`) |
| L2 | `read_card` | L1 id | Card with body `probe`, tool_state = mapped `ready` | id `<TEAM>-0` -> `not_found` |
| L3 | `update_card` | L1 id, body `probe 2` | Card body `probe 2`; other fields unchanged | — |
| L4 | `set_state` | L1 id, `in_progress` | tool_state = `states.in_progress` | kit_state mapped to a name the team lacks -> `state_unmapped` |
| L5 | `set_state` collapse | L1 id, `in_qa` with no `in_qa` key | tool_state = `states.in_review` | — |
| L6 | `comment` | L1 id, event block (CONTRACT) | comment_id | — |
| L7 | `list_comments` | L1 id, marker `sdd-kit:event` | exactly the L6 comment, oldest first | — |
| L8 | kit_state from events | `read_card` L1 | kit_state = state in L6 block | tool state moved by hand -> both shown, user asked |
| L9 | `create_card` with parent | child of L1 | child CardRef | — |
| L10 | `link` / `list_links` | L1 relates L9; list L1 | Link[] has `parent`/child and `relates` | — |
| L11 | `store_evidence` | L1, a 1 KB text file | url in the card's Resources | expired signed URL -> retry prepare once |
| L12 | `set_state` terminal | L1, L9 -> `canceled` | tool_state = `states.canceled` | — |
| L13 | event round-trip | `comment` L1 with an `events.py render` block, `list_comments`, `events.py parse --authorized <whoami>` | state parsed; record whether Linear kept the HTML marker and `·` verbatim | marker stripped -> record it; the adapter needs a fix before release |
| L14 | plan hash round-trip | a plan block comment; `events.py plan-hash` on the posted text and on the text read back | equal hashes | — |
| L15 | `whoami` / `actor_permission` | viewer; a guest of the team | `linear:<id>`; `write` or `admin`; `read` | — |
| L16 | `ensure_label` | `blocked` absent, attended | asks, then `created`; again -> `exists` | unattended -> `capability_missing`, nothing created |
| L17 | `set_state` planned | L1, `planned`, no `planned` key | tool_state = `states.in_cycle` if mapped, else `states.ready` | — |
