<!--
SPDX-License-Identifier: CC-BY-SA-4.0
Adapted from Core Domain Charts by the DDD Crew (ddd-crew/core-domain-charts), CC-BY-SA-4.0.
Credit, source and changes: NOTICE.md in this directory. License: LICENSE in this directory.
-->
# Core Domain Chart (sdd-kit)

Places each (sub)domain or bounded context by model complexity (x) and business differentiation (y), so business and engineering argue the classification with the same picture. Written in the PRD at stage U4. One chart answers one question; do not load every piece of information into it.

## Table

| (Sub)domain or context | Complexity (0–1) | Differentiation (0–1) | Classification | Reason (one line each axis) |
|---|---|---|---|---|

Classification from the position:

| Region | Classification |
|---|---|
| high differentiation, high complexity | core |
| low differentiation, any complexity | supporting if specific to the business, generic if any business has it (buy or adopt) |
| high differentiation, low complexity | core candidate that is cheap today: say what would make it complex |

Engineers estimate complexity; business people estimate differentiation. Both values are bets: record the reason, not a false precision.

## Questions for differentiation

- How hard would it be for a new entrant, or an existing competitor, to match it?
- How much advantage (revenue, brand, engagement) does it give today, and could it give?
- What would repeated failures here do to the brand?

## Questions for complexity

- How hard is it to design and keep the conceptual model in software?
- Is the current solution more complex than the function it provides (accidental complexity)?
- Are there complex processes, calculations or decisions done outside the software?
- What scale must it run at, and does it need rare expertise?

## Mermaid

```mermaid
quadrantChart
  title Core domain chart
  x-axis Low complexity --> High complexity
  y-axis Low differentiation --> High differentiation
  quadrant-1 Core
  quadrant-2 Core candidate
  quadrant-3 Generic or supporting
  quadrant-4 Supporting
  Context A: [0.8, 0.9]
```
