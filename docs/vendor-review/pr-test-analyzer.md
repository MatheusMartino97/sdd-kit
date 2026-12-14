# pr-test-analyzer — nota de leitura

- URL: https://github.com/anthropics/claude-plugins-official
- Ref: `c976f697a0dd0ea98e9836908c6954f490674239`
- Licença: Apache-2.0, `plugins/pr-review-toolkit/LICENSE` (cópia local: `plugins/sdd-kit/agents/LICENSE-Apache-2.0`)
- Lido em 2026-12-14: `plugins/pr-review-toolkit/agents/pr-test-analyzer.md`, `plugins/pr-review-toolkit/LICENSE`, `plugins/pr-review-toolkit/.claude-plugin/plugin.json`
- Veredicto: copiado e adaptado (canal C, subagente em `plugins/sdd-kit/agents/`)

NOTICE: não existe em `plugins/pr-review-toolkit/` nem na raiz do upstream nesse SHA; nada a reproduzir. O arquivo upstream não tem linha de copyright; o autor declarado no plugin.json é Anthropic, e o cabeçalho registra isso.

Mudanças: trocados os cenários de "When to invoke" pelo despacho do review completo; referência a CLAUDE.md virou "arquivo de regras do repo". Virou revisor só leitura (`tools: Read, Grep, Glob`, não roda testes), com entradas do contrato 9.2. Novo passo: cada critério de aceite do card mapeado ao teste que o afirma. Saída em linhas JSON com a nota 1-10 mapeada (8-10 ou critério sem teste = blocker; 5-7 = major; 3-4 = minor; 1-2 fora), e última linha READY/BLOCKED.

Sem instrução escondida, sem chamada de rede, sem script. Upstream não declarava `tools`; a cópia restringe.
