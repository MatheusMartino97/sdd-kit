# silent-failure-hunter — nota de leitura

- URL: https://github.com/anthropics/claude-plugins-official
- Ref: `c976f697a0dd0ea98e9836908c6954f490674239`
- Licença: Apache-2.0, `plugins/pr-review-toolkit/LICENSE` (cópia local: `plugins/sdd-kit/agents/LICENSE-Apache-2.0`)
- Lido em 2026-12-14: `plugins/pr-review-toolkit/agents/silent-failure-hunter.md`, `plugins/pr-review-toolkit/LICENSE`, `plugins/pr-review-toolkit/.claude-plugin/plugin.json`
- Veredicto: copiado e adaptado (canal C, subagente em `plugins/sdd-kit/agents/`)

NOTICE: não existe em `plugins/pr-review-toolkit/` nem na raiz do upstream nesse SHA (só há NOTICE em outro plugin, que não cobre este arquivo); nada a reproduzir. O arquivo upstream não tem linha de copyright; o autor declarado no plugin.json é Anthropic, e o cabeçalho registra isso.

Mudanças: tirados os exemplos de uso e as convenções de log de outro projeto (funções de log nomeadas, IDs de erro num arquivo de constantes, rastreio em ferramenta externa); agora vêm do arquivo de regras do repo. Virou revisor só leitura (`tools: Read, Grep, Glob`), com entradas do contrato 9.2 (card, diff em SHA fixo, regras, plano aprovado). Saída em linhas JSON `{id, severity, file, line, claim, evidence}` com CRITICAL/HIGH/MEDIUM mapeados para blocker/major/minor, e última linha READY/BLOCKED.

Sem instrução escondida, sem chamada de rede, sem script. Upstream não declarava `tools` (herdava todas); a cópia restringe.
