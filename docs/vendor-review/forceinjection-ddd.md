# forceinjection-ddd — nota de leitura

- URL: https://github.com/ForceInjection/domain-driven-design-skills
- Ref: `8923ce99f228da64ef1ae2fe7f94b578e3046acb`
- Licença: Apache-2.0, `LICENSE (raiz)`; o apêndice de copyright do LICENSE não foi preenchido (sem titular nomeado); não existe arquivo NOTICE na árvore
- Lido em 2026-12-14: `LICENSE`, `.gitmodules`, `AGENTS.md`, `skills/{ddd-discover,ddd-subdomains,ddd-contexts,ddd-context-map,ddd-aggregates,ddd-model-review,ddd-scope}/SKILL.en.md`
- Veredicto: copiado e adaptado (canal C), arquivos derivados ficam Apache-2.0

Usado em: `plugins/sdd-kit/skills/ddd-eventstorming/` (de ddd-discover), `ddd-strategic/` (de ddd-subdomains + ddd-contexts + ddd-context-map), `ddd-model-review/` (de ddd-model-review). Cabeçalho SPDX Apache-2.0 com "Copyright 2026 ForceInjection (domain-driven-design-skills contributors)" e LICENSE no diretório de cada skill.

Mantido: tabelas de saída, checklists de validação, gatilhos de retorno (conflito de termos > 20%, expressão de invariantes < 60%, completude de eventos < 70%, ciclo ou mais de 3 upstreams, invariante que cruza contextos) e o limite de 3 voltas por caminho. Cortado: notas de 0 a 10, benchmark com implementações de referência, invocação `@skill`, exemplos, mínimos fixos de "5 modos de falha" e "3 pontos de colaboração", estratégia de versionamento, ddd-scope, ddd-domain-interactions e ddd-openspec-bridge. O gatilho de > 5 termos irreconciliáveis foi trocado pela regra de 20% do desenho (14.2).

ddd-aggregates foi lido e não copiado: o ddd-aggregate do kit é MIT, escrito do zero (template ddd-crew + checklist de Evans e Vernon); dele ficaram só ideias não protegidas (limiares dos gatilhos de retorno). Sem instrução ao agente nas skills; `AGENTS.md` é guia do próprio repo (para o Qoder), não copiado. Sem scripts nem rede; o único submódulo aponta para um repo de exemplo (dddsample-core) e não foi lido.
