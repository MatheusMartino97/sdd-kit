<!--
SPDX-License-Identifier: MIT
Copyright (c) 2026 Matt Pocock
Modified from https://github.com/mattpocock/skills/blob/dc4eb4d7e5e8c7a6720fb10d7823984ad11b49bf/skills/engineering/to-spec/SKILL.md: only the section template (<spec-template>) kept; process, issue-tracker publishing and ready-for-agent label removed; precedence note for the PRD fields of design 6.4 added; sdd-kit evidence definition (source, independence, depth by scale) added outside the template

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
-->
# Spec section template

Section model the prd-writing skill fills when writing a PRD (stage U4). The PRD fields of design 6.4 win where they differ:

- The PRD's list is the 6.4 list (problem, appetite, solution sketch, P0 ≤ 5 items, success metric, counter-metric, risks, positioning for a new product only, DDD proposal). Use the sections below to deepen those fields, never to replace or add required fields.
- "Problem Statement" feeds 6.4 Problem (with the U3 sources). "Solution" feeds 6.4 Solution sketch: no technical design in a PRD.
- "User Stories" support P0; they do not raise the P0 cap of 5.
- "Implementation Decisions" and "Testing Decisions" do not belong in a PRD (6.4 has no technical design); they go to the RFC of stage 4 or to the cards. Skip them in U4.
- "Out of Scope" and "Further Notes" are optional in a PRD.
- Headings and text are rendered in `language` from config.

## Evidence (sdd-kit; the one definition discover, research-synthesis, user-interview and prd-critic cite)

- **Source**: one origin of evidence, of one kind: `interview` (what a person said or did), `data` (a number with its source and period), `report` (a written account not produced for this request: ticket, support message, incident note, review), or `owner_judgment` (the doc owner's stated rationale; counts only when the requester is the owner or the request is internal tooling).
- **Independent**: two sources are independent when they come from different people or different systems. Two quotes from one person are one source; a report that repeats an interview is not a second source; three interviews with three different people are three sources.
- **Depth by scale** (the bar U3 aims for; proportional to what is at stake):

| Doc | Requester | Bar |
|---|---|---|
| `feature` | owner (`self`) or internal tooling | 1 source; `owner_judgment` accepted |
| `feature` | external (client, user, other team) | 2 independent sources |
| `project` | any | 3 independent sources, at least 2 kinds |
| `new_product` | any | 3 independent sources of the three kinds `interview`, `data`, `report`, plus market validation |

- Below the bar: the gap is written in `## Problema` and the PRD goes on; the critic reports it as a concern (`DONE_WITH_CONCERNS`). Only a problem with no source at all, or a `new_product` below its bar, is `NEEDS_CONTEXT`.
- Bugs and improvements are cards, not docs: they never wait on evidence.

<spec-template>

## Problem Statement

The problem that the user is facing, from the user's perspective.

## Solution

The solution to the problem, from the user's perspective.

## User Stories

A LONG, numbered list of user stories. Each user story should be in the format of:

1. As an <actor>, I want a <feature>, so that <benefit>

<user-story-example>
1. As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending
</user-story-example>

This list of user stories should be extremely extensive and cover all aspects of the feature.

## Implementation Decisions

A list of implementation decisions that were made. This can include:

- The modules that will be built/modified
- The interfaces of those modules that will be modified
- Technical clarifications from the developer
- Architectural decisions
- Schema changes
- API contracts
- Specific interactions

Do NOT include specific file paths or code snippets. They may end up being outdated very quickly.

Exception: if a prototype produced a snippet that encodes a decision more precisely than prose can (state machine, reducer, schema, type shape), inline it within the relevant decision and note briefly that it came from a prototype. Trim to the decision-rich parts, not a working demo, just the important bits.

## Testing Decisions

A list of testing decisions that were made. Include:

- A description of what makes a good test (only test external behavior, not implementation details)
- Which modules will be tested
- Prior art for the tests (i.e. similar types of tests in the codebase)

## Out of Scope

A description of the things that are out of scope for this spec.

## Further Notes

Any further notes about the feature.

</spec-template>
