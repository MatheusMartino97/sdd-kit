<!--
SPDX-License-Identifier: CC-BY-SA-4.0
Adapted from the EventStorming Glossary & Cheat Sheet and the DDD Starter Modelling Process (Discover step) by the DDD Crew
(ddd-crew/eventstorming-glossary-cheat-sheet, ddd-crew/ddd-starter-modelling-process), CC-BY-SA-4.0.
Credit, source and changes: NOTICE.md in this directory. License: LICENSE in this directory.
-->
# Big Picture EventStorming in markdown (sdd-kit)

A written stand-in for a wall of sticky notes, filled in the PRD at stage U3. Goal: a shared picture of the whole flow, where it hurts, and where the boundaries start to show. It replaces neither a workshop nor the people who know the domain: anything they have not confirmed is a hotspot.

## Steps

1. **Chaotic exploration.** List every domain event anyone can think of, unordered. A domain event is a business fact in the past tense that matters to domain experts (e.g. "Order placed").
2. **Enforce the timeline.** Order the events left to right; parallel streams become separate rows. Merge real duplicates; two notes with the same words and different meanings are not duplicates: mark a hotspot.
3. **Hotspots.** Mark every conflict, question, friction, disagreement or language inconsistency where it happens.
4. **Pivotal events.** Pick the few events that change the phase of the business (the ones most people care about).
5. **People and systems.** Add the actor (person, team, department) and the system (any tool, from a spreadsheet to a service) around each event.
6. **Opportunities.** After the timeline is consistent, add opportunities next to hotspots.
7. **Emerging boundaries.** Group events between pivotal events and around actors; each group is a candidate bounded context, not a decision.

## Output in the PRD

### Timeline

| # | Domain event (past tense) | Actor | System | Pivotal? | Hotspot |
|---|---|---|---|---|---|

Cover the main path and at least two exception or rollback paths.

### Hotspots

| # | Event or place | Problem (conflict, question, friction) | Kind (language, consistency, integration, compliance) | Who must confirm |
|---|---|---|---|---|

### Opportunities

| # | Next to hotspot | Opportunity |
|---|---|---|

### Candidate terms

| Term | Meaning heard | Where used | Conflict (same name, other meaning / synonym) |
|---|---|---|---|

### Emerging boundaries

| Candidate context | Events (from # to #) | Pivotal event at the edge | Actors |
|---|---|---|---|
