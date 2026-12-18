<!--
SPDX-License-Identifier: MIT
Copyright (c) 2026 Matt Pocock
Modified from https://github.com/mattpocock/skills/blob/dc4eb4d7e5e8c7a6720fb10d7823984ad11b49bf/skills/engineering/domain-modeling/GLOSSARY-FORMAT.md (with the glossary rules of skills/engineering/domain-modeling/SKILL.md at the same SHA): only the term format and the glossary rules kept; file locations mapped to <domain_path>/contexts/<context>/glossary.md and context-map.yaml (design 14.1); ADR guidance, session behaviour and GLOSSARY-MAP.md removed; status field added; terms settled upstream (groom, design, breakdown) in the card's Termos field and written by build without asking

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
# Glossary format

Format of `<domain_path>/contexts/<context>/glossary.md` (design 14.1), one file per bounded context. Read by the ddd-glossary skill. Contexts and their relations live in `<domain_path>/context-map.yaml`, not here.

## Structure

```md
# {Context Name}

{One or two sentence description of what this context is and why it exists.}

## Language

**Order**:
{A one or two sentence description of the term}
_Avoid_: Purchase, transaction

**Invoice**:
A request for payment for an **Order**, sent to its **Customer** after delivery.
_Avoid_: Bill, payment request

**Customer**:
A person or organization that places an **Order**.
_Avoid_: Client, buyer, account
```

sdd-kit addition: every term carries a status line, `_Status_: active` or `_Status_: superseded → **<new term>**`. A retired term stays in the file as `superseded`; it is never deleted. Example and synonyms required by design 14.1 go as `_Example_:` and under `_Avoid_`.

## Rules

- **Be opinionated.** When multiple words exist for the same concept, pick the best one and list the others under `_Avoid_`.
- **Keep definitions tight.** One or two sentences max. Define what it IS, not what it does.
- **Bold other glossary terms inside a definition.** When a definition mentions another term, write it as `**Order**`, and let the sentence around it say how the two relate.
- **Only include terms specific to this project's context.** General programming concepts (timeouts, error types, utility patterns) don't belong even if the project uses them extensively. Before adding a term, ask: is this a concept unique to this context, or a general programming concept? Only the former belongs.
- **Group terms under subheadings** when natural clusters emerge. If all terms belong to a single cohesive area, a flat list is fine.
- **A glossary and nothing else.** The file is totally devoid of implementation details: never a spec, a scratch pad or a record of implementation decisions.
- **Create lazily.** Create the file when the first term of the context is resolved, not before.
- **Settle upstream, write in the card's PR.** A new or changed term is settled before build: at groom, design or breakdown, as a decision when the code and docs cannot answer it, and written into the card's `## Termos` with its definition (`reference/card-template.md`). Build copies it into the glossary in the PR of that card without asking; do not batch across cards. A term build meets that no card settled is a stop (`blocked: missing_requirement` unattended), never a question mid-build.
