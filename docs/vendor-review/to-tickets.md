# to-tickets — nota de leitura

- URL: https://github.com/mattpocock/skills
- Ref: `dc4eb4d7e5e8c7a6720fb10d7823984ad11b49bf`
- Licença: MIT, `LICENSE (raiz)`; cópia em `plugins/sdd-kit/skills/to-tickets/LICENSE`
- Lido em 2026-12-14: `skills/engineering/to-tickets/SKILL.md`
- Veredicto: copiado e adaptado (canal C)

Entrada limitada a PRD `go` ou RFC aprovada. Cortados: setup-matt-pocock-skills, publicação no tracker, arquivos locais por ticket, rótulo ready-for-agent e `disable-model-invocation`. A saída é uma lista proposta que o `/sdd-kit:breakdown` cria por `create_card`, `link`, `create_milestone`, `link_doc`. Acrescentados: critérios de aceite testáveis obrigatórios, cobertura dos P0, apetite, marcos e regras de fronteira DDD (14.2). Regras de fatia vertical e expand–contract mantidas. agents/openai.yaml não copiado. Sem instrução escondida, sem rede, sem script.

Mudança na 0.5.0: o corpo do card passa a ser o template único do kit (`plugins/sdd-kit/reference/card-template.md`), com prova por critério, bloco `done_when`, decisões, termos e áreas de risco tiradas dos arquivos que a fatia vai tocar. A exploração do código ficou obrigatória. O quiz foi trocado pelas checagens e pela aprovação única do `/sdd-kit:breakdown`.
