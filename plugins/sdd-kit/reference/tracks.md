# Tracks and classification

`<plugin root>` = two directories above any skill's base directory. Read `<plugin root>/adapters/CONTRACT.md` before any card or code operation.

## Tracks (stored ids, design 4.1)

| id | label pt-BR | band | rigor | stages |
|---|---|---|---|---|
| `trivial` | Trivial | normal | 1 | build -> pr -> ship -> ship --prod |
| `fix` | Correção | normal | 2 | groom (short) -> build (failing test first) -> pr -> review (light) -> ship -> accept -> ship --prod |
| `standard` | Padrão | normal | 3 | groom (full) -> design (short plan) -> build -> pr -> review (full) -> qa if `has_ui` and the diff touches `ui_paths` -> ship -> accept -> ship --prod (on `standard`, its event is the card's retro event, design 4.1 step 11: no separate retro event) |
| `architecture` | Arquitetura | normal | 4 | groom (full) -> design (RFC + ADR + design review) -> breakdown into child cards of other tracks; the parent closes when its children close |
| `investigation` | Investigação | investigation | - | investigate (time box, knowledge not code) -> reclassify the same card or cancel |
| `incident` | Incidente | incident | - | incident: build -> pr -> ship -> ship --prod (asks); postmortem, prevention (and post-merge review if a risk area) cards created at classification |

"Above"/"below" exist only in the normal band. The gate is never skipped. Deferred bureaucracy becomes a card at classification.

## Size and risk

- Size = added + removed lines of the diff, excluding `generated` globs (default: `*.lock`, `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `poetry.lock`, `uv.lock`, `Cargo.lock`, `go.sum`).
- Risk = uncertainty (do I know how?) + reach (`risk_areas`) + reversal (does a revert or flag undo it?).

## Classification

1. Hard rules: a `risk_areas.path` glob matching any file of the expected or real diff, or a `risk_areas.topic` found in the card text or diff (cite the evidence), raises the minimum to `standard`.
2. Otherwise the minimum is `trivial`. Propose the minimum or above, with a one-line reason and an estimated size.
   - `trivial`: wording, config value, one-line obvious change; no behavior a test would pin; revert undoes it.
   - `fix`: reproducible defect with a clear cause; the fix is a failing test plus a small change.
   - `standard`: new behavior or several files of logic within one context; a short plan (<= 7 steps) covers it.
   - `architecture`: > 7 plan steps, more than one context, a public contract or stored-data change that needs an RFC/ADR.
   - `investigation`: the question must be answered before anyone can estimate (unknown cause, option choice); no code.
   - `incident`: production is down or losing data now. Never raised by a risk area mid-outage: a `standard` post-merge review card is created instead.
3. Proposal format, one line, in the output language:
   `<id> (<label>) · <reason>, <risk area or "sem área de risco">, ~<n> linhas · kit <version>. Começo?`
4. Confirmation: offer exactly `Sim` / `Subir para <next track up>` / `Outra trilha`. With effective `confirm: risky` (user config, unless the project sets `confirm: always`), skip the question for `trivial`, `fix` and `investigation` without a risk area and say the track instead (design 4.3 rule 5: ask only for `standard`, `architecture`, `incident` or a risk-area touch).
5. Record `proposed` and `confirmed` in the first event block. A different confirmation adds `change: {from, to, reason: user_choice}`.

## Alarms during work (stop and propose a new track)

| Alarm | Threshold |
|---|---|
| Diff above estimate | size > `size_alarm_factor` (default 2) × estimate and > 50 lines |
| Unplanned risk area | any diff file matches a `path`, or a `topic` appears |
| Unknown | cannot write the failing test or plan within about 30 min of work -> propose `investigation` |
| Down | `standard` finished with <= 30 lines and no risk area may skip QA, only with the user's confirmation; never below the risk minimum |

A new track needs the user's confirmation and adds an event with `change: {from, to, reason: size|risk_area|unknown|scope_change}`.

## Always ask, in every track

Production deploy; any message to a real person (any channel outside this card, PR and project docs, or an @mention/assignment of someone else); any change to a secret or credential.
