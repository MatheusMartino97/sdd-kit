---
name: ship
description: Merge an approved sdd-kit PR and deploy to the test environment (9a), or with --prod deploy an accepted card to production (9b). Use only when /sdd-kit:flow reaches ship or the user runs /sdd-kit:ship.
metadata:
  sdd-kit:
    stage: "9"
    requires: [card_adapter, code_host_auth]
---

# /sdd-kit:ship <card|pr> [--prod]

`<plugin root>` = two directories above this skill's base directory. Operations per `<plugin root>/adapters/CONTRACT.md` and the deploy adapter.

## 9a (no flag): merge and test deploy

1. Guards, all on the current head: gate green (run it if not run on this head); `pr_status.ci` is `green` or `none`; no conflicts; `fix`: review ended `pronto para aprovação`.
2. Approval: show `PR <url> · head <short sha> · CI <ci> · gate verde · trilha <track>` and ask `Aprovo o merge?`. Only a yes from the user in this session, for this head, counts. Record it: `pr_comment` with `<!-- sdd-kit:approved <full head sha> -->` and the line `sdd-kit:approved <full head sha>`. A standing authorization counts only if the user gave it in words, for this repository, for merges (never for production); quote it verbatim in the comment, which still names the exact head SHA whose gate and CI you just checked.
3. `merge_pr(pr, squash)` with the approved SHA. `ci_red`/`not_mergeable` -> stop and show.
4. `deploy(test, merge_sha)`, then `health(test)` and `deployed_version(test)`; the version must match the merge SHA (prefix >= 7).
5. Clean up from the main checkout, on the default branch: `bash <plugin root>/scripts/cleanup-card-branch.sh <branch>`. Exit 3: show the listed files and ask; only on a yes rerun with `--force` (the files are discarded).
6. `set_state(delivered)` (collapses per CONTRACT) and append the event (`cmd: ship · state: delivered`, `approved: <sha>`).
7. Next: `fix` -> `sdd-kit:accept`; `trivial` -> 9b.

## 9b (--prod)

1. Entry: `accepted`; `trivial`: `delivered`.
2. Ask every time, even with any standing authorization: `Deploy de produção de <merge sha> (<card>)? Sim/Não`. No yes -> stop, state unchanged.
3. `deploy(prod, merge_sha)`, `health(prod)`, `deployed_version(prod)` must equal the merge SHA.
4. `set_state(released)` and append the event (`cmd: ship --prod · state: released`).
5. Parent card: if `list_links(card)` shows a parent of track `architecture` (from its events) whose children are all terminal, close the parent too (design 5.1).

Failure at any deploy, health or version step: stop, show the output, leave the state as is, ask.
