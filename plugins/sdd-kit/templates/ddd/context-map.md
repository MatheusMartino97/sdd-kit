<!--
SPDX-License-Identifier: CC-BY-SA-4.0
Adapted from Context Mapping by the DDD Crew (ddd-crew/context-mapping), CC-BY-SA-4.0.
Credit, source and changes: NOTICE.md in this directory. License: LICENSE in this directory.
-->
# Context map (sdd-kit)

The map records how bounded contexts and their teams touch each other. Source of truth: `<domain_path>/context-map.yaml` (format in `plugins/sdd-kit/skills/domain/SKILL.md`); the diagram is generated from it, never drawn by hand. In a PRD (stage U4) a change to the map is proposed with the table below; `/sdd-kit:domain apply` writes it after `go`.

## Proposed change (PRD)

| Change | Upstream | Downstream | Pattern(s) | Contract | Owner of the contract | Reason |
|---|---|---|---|---|---|---|
| add / change / remove | | | | | | |

Every relation has at least one pattern and one owner. The `domain lint` refuses a relation without them.

## Team relationships

| Relationship | Meaning |
|---|---|
| mutually dependent | both sides must ship together to succeed; needs constant coordination |
| upstream / downstream | the upstream's changes affect the downstream, not the reverse |
| free | changes on either side do not affect the other |

## Patterns (values of `pattern` in context-map.yaml)

| Value | Side | Use when |
|---|---|---|
| `open-host-service` | upstream | many consumers need the same access: one public protocol, kept coherent |
| `published-language` | either | the two models need a documented shared exchange format; often with open-host-service |
| `anticorruption-layer` | downstream | the upstream model must not leak in: a translating layer keeps the downstream model clean |
| `conformist` | downstream | translation costs more than adopting the upstream model as is |
| `shared-kernel` | both | a small, explicit piece of model and code is shared and changed only by agreement |
| `partnership` | both | failure of either side fails both: plan and integrate together |
| `customer-supplier` | both | upstream plans with the downstream's priorities as input |
| `separate-ways` | both | no meaningful relation: each side solves its own need |
| `big-ball-of-mud` | either | marks a muddled model; keep it from spreading into other contexts |

A core context that receives a model from another context is protected by `anticorruption-layer` or an equivalent translation, or the reason is written in the Reason column.

## Good maps

- One small map per question (who influences whom, how one model spreads), not one map with everything.
- Say which patterns the map uses and what each means for the people reading it.
- No cycles between contexts; a context with more than three upstreams is a sign of a context doing too much.

## Mermaid (generated)

`python3 <plugin root>/scripts/domain-lint.py <domain_path> --mermaid` prints the diagram from the YAML.
