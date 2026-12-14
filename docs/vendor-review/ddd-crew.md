# ddd-crew — nota de leitura

Licença conferida por `gh api repos/ddd-crew/<repo>` (campo `license`: CC-BY-SA-4.0) e pelo arquivo de licença de cada repo no SHA abaixo. Os READMEs trazem selo "CC BY 4.0"; o kit segue o arquivo de licença (CC-BY-SA-4.0), que também atende a CC BY 4.0. Cópias só em `templates/ddd/`, com `LICENSE` (CC-BY-SA-4.0) e `NOTICE.md` (crédito, fontes e o que mudou).

| Repo | Ref | Licença (arquivo) | Lido em 2026-12-14 | Usado em |
|---|---|---|---|---|
| https://github.com/ddd-crew/bounded-context-canvas | `4fa482d6521d9f4e4a0e26a639d52d01754cb07a` | CC-BY-SA-4.0, `LICENCE.md` | `README.md`, `tools/yaml-version/README.md`, `tools/yaml-version/bounded-context-canvas.yaml` | `templates/ddd/bounded-context-canvas.md` |
| https://github.com/ddd-crew/aggregate-design-canvas | `16b6546bc0f9684a9f26de11fc415149619cd495` | CC-BY-SA-4.0, `LICENSE.md` | `README.md` | `templates/ddd/aggregate-design-canvas.md` |
| https://github.com/ddd-crew/core-domain-charts | `753e0a83a148d91d0f01b24dc3a2f7004aa58bd9` | CC-BY-SA-4.0, `LICENCE.md` | `README.md` | `templates/ddd/core-domain-chart.md` |
| https://github.com/ddd-crew/context-mapping | `6362f2793fd57e8d6e0dc78ed1dbf797ce5aa6c8` | CC-BY-SA-4.0, `LICENCE.md` | `README.md` | `templates/ddd/context-map.md` |
| https://github.com/ddd-crew/eventstorming-glossary-cheat-sheet | `e9bcda0fb110bd9525929764419ec55978bec354` | CC-BY-SA-4.0, `LICENSE` | `README.md` | `templates/ddd/eventstorming-big-picture.md` |
| https://github.com/ddd-crew/ddd-starter-modelling-process | `1eff6def298d4212ceaf297e00970b0505347b5a` | CC-BY-SA-4.0, `LICENCE.md` | `README.md` (passo Discover) | `templates/ddd/eventstorming-big-picture.md` |

- Veredicto: modelos adaptados (canal C, CC-BY-SA-4.0), reescritos como markdown para agente e PR; imagens, quadros Miro/draw.io/Excalidraw/HTML, traduções e exemplos não copiados. As citações do DDD Reference de Evans no README de context-mapping não foram reproduzidas: as definições dos padrões foram reescritas em uma linha cada.
- Skills MIT do kit citam os modelos por caminho, nunca inline (15.1).
- Sem instrução ao agente, sem scripts executados. `bounded-context-canvas/tools/yaml-version` usa gomplate para gerar SVG: não entra.
- ddd-crew/ai-ddd-prompts-and-rules: não lido nesta rodada e não copiado (14.4: contém instrução ao agente; só a ideia do status `superseded` entra, já no `reference/glossary-format.md`).
