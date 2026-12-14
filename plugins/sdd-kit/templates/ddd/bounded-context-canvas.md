<!--
SPDX-License-Identifier: CC-BY-SA-4.0
Adapted from the Bounded Context Canvas v5 by the DDD Crew (ddd-crew/bounded-context-canvas), CC-BY-SA-4.0.
Credit, source and changes: NOTICE.md in this directory. License: LICENSE in this directory.
-->
# Bounded Context Canvas (sdd-kit)

One canvas per bounded context. In a PRD (stage U4) it is a proposal written as markdown; after `go`, `/sdd-kit:domain apply` writes the same fields as the YAML frontmatter of `<domain_path>/contexts/<name>/CONTEXT.md`. Fill `name` and `purpose` first, then the rest in any order. A section you cannot fill yet goes to `open_questions`, never invented.

Generated files carry only the field names below and the user's content: drop every `#` guidance comment.

```yaml
---
name: billing                      # slug; equals the directory name and the entry in context-map.yaml
purpose:                           # why the context exists and what it does, in business language, no technology
strategic_classification:
  domain:                          # core | supporting | generic (must equal context-map.yaml)
  business_model:                  # revenue | engagement | compliance | cost reduction (one or a list)
  evolution:                       # genesis | custom built | product | commodity
domain_roles: []                   # behaviour of the context, e.g. draft, execution, analysis, gateway
owner:                             # team or person that decides about this context
inbound_communication:             # collaborations started by others
  - collaborator:                  # other context, frontend, user interaction or external system
    type:                          # bounded context | frontend | user interaction | external system | other
    relationship:                  # pattern from templates/ddd/context-map.md
    messages:
      - type:                      # command | query | event
        name:
outbound_communication:            # collaborations this context starts (same shape)
  - collaborator:
    type:
    relationship:
    messages:
      - type:
        name:
glossary: glossary.md              # the ubiquitous language lives in the glossary file, not here
business_decisions: []             # key rules and policies of the context
assumptions: []                    # what the design takes as true without proof
verification_metrics: []           # signals that the boundary is right or wrong (e.g. changes that also touch another context)
open_questions: []
---
```

## Checks before proposing the canvas

- The purpose names no technology and fits in two sentences.
- Every message name is coherent with the purpose and with the other messages.
- Each message has the right type (a command that should be an event, or the reverse).
- The interface is not too wide (many distinct message types) and exposes no internals.
- No message looks like it belongs to another context; try moving one and see what changes.
- Each inbound and outbound collaborator also appears as a relation in the context map, with pattern and owner.
