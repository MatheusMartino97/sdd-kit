<!--
SPDX-License-Identifier: CC-BY-SA-4.0
Adapted from the Aggregate Design Canvas v1.1 by the DDD Crew (ddd-crew/aggregate-design-canvas), CC-BY-SA-4.0.
Credit, source and changes: NOTICE.md in this directory. License: LICENSE in this directory.
-->
# Aggregate Design Canvas (sdd-kit)

One canvas per aggregate of a core context, written in the stage 4 design of the card and summarised in the ADR. Work the sections in order; each one tests the boundary chosen in the previous ones. Generated text carries only the headings below and the user's content.

## 1. Name

Name from the glossary. Where the life span matters, put it in the name (e.g. a billing period).

## 2. Description

Main responsibilities, why this boundary, and the trade-offs against the alternatives considered.

## 3. State transitions

| From | Command | To |
|---|---|---|

Many transitions can mean a process that should be split. Only trivial transitions can mean an anaemic aggregate whose logic moved to services.

## 4. Enforced invariants

| Invariant (always true after any command) | Checked on command |
|---|---|

Many invariants mean high local complexity.

## 5. Corrective policies

| Relaxed rule | Policy that corrects it later | Trigger event |
|---|---|---|

Rules taken out of the boundary (to reduce concurrency conflicts) need a policy that fixes the inconsistency afterwards. Many policies mean logic pushed outside the aggregate.

## 6. Handled commands and 7. Created events

| Command | Pre-conditions | Events created |
|---|---|---|

Every command creates at least one event or rejects; every event comes from a command listed here.

## 8. Throughput

| Metric | Average | Maximum |
|---|---|---|
| Command handling rate (per instance, per minute) | | |
| Concurrent clients per instance | | |
| Concurrency conflict chance | low / medium / high | low / medium / high |

High rate with many clients = high conflict chance: consider a smaller boundary with corrective policies. Compare the alternatives on the same table.

## 9. Size

| Metric | Average | Maximum |
|---|---|---|
| Event growth rate (events per instance per day) | | |
| Instance lifetime | | |
| Events per instance (growth × lifetime) | | |

Many events slow down command handling (snapshots help). A long or endless lifetime hints that the aggregate should be scoped to a period.
