# templates/ddd: credit and changes

The files in this directory are adaptations of works by the **DDD Crew** (https://github.com/ddd-crew) and its contributors, licensed under the Creative Commons Attribution-ShareAlike 4.0 International License (CC-BY-SA-4.0, full text in `LICENSE`). This directory is shared under the same license. The rest of sdd-kit is MIT except files marked otherwise; nothing outside this directory copies these files, skills cite them by path.

The upstream READMEs carry a "CC BY 4.0" badge while each repository's license file is CC-BY-SA-4.0; this adaptation follows the license file (CC-BY-SA-4.0), which also satisfies CC BY 4.0. No warranties are given (license section 5).

## Sources (read 2026-12-14, pinned at the commit read)

| File here | Upstream | Commit | Contributors credited upstream |
|---|---|---|---|
| `bounded-context-canvas.md` | https://github.com/ddd-crew/bounded-context-canvas (`README.md`, `tools/yaml-version/bounded-context-canvas.yaml`) | `4fa482d6521d9f4e4a0e26a639d52d01754cb07a` | Kenny Baas, Kim Lindhard, Michael Plöd, Maxime Sanglan-Charlier, and the repository contributors |
| `aggregate-design-canvas.md` | https://github.com/ddd-crew/aggregate-design-canvas (`README.md`) | `16b6546bc0f9684a9f26de11fc415149619cd495` | Mathew McLoughlin, Marijn Huizendveld, and the repository contributors |
| `core-domain-chart.md` | https://github.com/ddd-crew/core-domain-charts (`README.md`) | `753e0a83a148d91d0f01b24dc3a2f7004aa58bd9` | Eduardo da Silva, and the repository contributors |
| `context-map.md` | https://github.com/ddd-crew/context-mapping (`README.md`) | `6362f2793fd57e8d6e0dc78ed1dbf797ce5aa6c8` | Kacper Gunia, Nick Tune, and the repository contributors |
| `eventstorming-big-picture.md` | https://github.com/ddd-crew/eventstorming-glossary-cheat-sheet (`README.md`) | `e9bcda0fb110bd9525929764419ec55978bec354` | Kenny Baas-Schwegler, Chris Richardson, and the repository contributors; EventStorming by Alberto Brandolini |
| `eventstorming-big-picture.md` (Discover step) | https://github.com/ddd-crew/ddd-starter-modelling-process (`README.md`) | `1eff6def298d4212ceaf297e00970b0505347b5a` | Ciaran McNulty, Eduardo da Silva, Gien Verschatse, James Morcom, Maxime Sanglan-Charlier, Javiera Javichi, and the repository contributors |

Upstream contributor lists are in each repository's README and contributors graph at the commit above.

## What changed

- **All files:** rewritten as markdown text for an AI agent and a pull request instead of a visual canvas (images, Miro, draw.io, Excalidraw and HTML tools dropped); guidance condensed and reworded; sdd-kit stages (U3, U4, 4) and `<domain_path>` paths added; translations, workshop logistics, links and examples dropped; quotations from the DDD Reference not reproduced.
- **bounded-context-canvas.md:** v5 sections kept as YAML frontmatter fields of `CONTEXT.md`; `owner` added; the ubiquitous-language section replaced by a pointer to the context's `glossary.md`; interface design tips turned into a check list; one check added (each collaborator appears in the context map).
- **aggregate-design-canvas.md:** the nine sections kept as headed tables; the conflict-chance and size charts replaced by low/medium/high columns.
- **core-domain-chart.md:** the chart became a table plus a Mermaid quadrant chart; a region-to-classification table added; the assessment questions shortened and split by axis; the portfolio, team-topologies and migration variants dropped.
- **context-map.md:** pattern and relationship definitions reworded in one line each and bound to the `pattern` values of `context-map.yaml`; proposal table for the PRD added; the ACL rule for core inputs and the no-cycle / three-upstreams sign added (sdd-kit rules); Context Mapper and the Miro starter kit dropped (vocabulary only).
- **eventstorming-big-picture.md:** only Big Picture kept (process-modelling and software-design levels dropped); the workshop steps rewritten as written steps; output tables for the PRD added (timeline, hotspots with who must confirm, opportunities, candidate terms, emerging boundaries); the exception-path minimum added.
