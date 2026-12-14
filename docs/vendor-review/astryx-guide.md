# astryx-guide — nota de leitura

- URL: https://github.com/Firzus/agent-skills/tree/7dc09e568e1b69e30ac3096ed04861655860cf64/skills/web/astryx
- Ref: `7dc09e568e1b69e30ac3096ed04861655860cf64` (registro 13.4)
- Licença: MIT, `LICENSE` na raiz (Copyright (c) 2026 Firzus)
- Lido em 2026-12-14: `skills/web/astryx/{SKILL.md,cli-and-agents.md,setup.md,styling-components.md,theming-tokens.md,migration-layout-i18n.md}`; conferido contra `meta/astryx` `v0.7.24` (`43ab386…`): lista de comandos e opções globais do CLI, opções de `init`, `exports` de `@astryxdesign/core` e `@astryxdesign/theme-neutral`, docs do CLI (`getting-started`, `working-with-ai`, estilo, tema, camadas), rota `llms.txt` do docsite
- Canal: C (só o `SKILL.md`). Etapa 5 com tela, mesmo papel do astryx oficial. Passo 9.

## Conferência contra v0.7.24

Confere:
- imports por subcaminho (`@astryxdesign/core/Button`);
- `Theme`, `useTheme` e `defineTheme` em `core` e `core/theme`;
- `mode` padrão `'system'`;
- ordem `xstyle` → Tailwind → `className` e "sem `!important`";
- guarda `@media (hover: hover)`;
- linha `@layer` com Tailwind (a mesma das docs);
- swizzle sem compilador StyleX sai sem estilo;
- sem `astryx add`;
- `doctor`, `swizzle`, `upgrade`, `discover`, `--dense`, `--json`, `--lang`, `--detail`;
- `theme-neutral/built`.

Desatualizado ou errado:
- a ordem do fluxo: a v0.7.24 começa por `astryx build`, não por `template --list`;
- não existem os comandos `layout` e `validate-integration`; existem `integration`, `mcp` e `gap-report`;
- a chave MCP `xds`: as docs usam `astryx`;
- "não há `llms.txt`": o docsite tem;
- o caminho do binário: é `clients/cli/bin/astryx.mjs`;
- `init` não é assistente nem instala pacotes; é não interativo e grava o bloco de agente;
- faltam `@stylexjs/stylex` e o piso React 19;
- as opções de `--agent` agora incluem `hermes`, `muse` e `all`.

Instruções ao agente: rodar `init --features agents --agent claude`, que grava `CLAUDE.md`; criar `~/.cursor/rules`; ligar o MCP hospedado. Nenhuma escondida. Sem scripts nem rede próprios.

## Veredicto

Passa com correções: copiado e adaptado para `plugins/sdd-kit-design/skills/astryx-guide/SKILL.md`, com aviso MIT no topo e `LICENSE` ao lado. Mudanças:
- descrição restrita a `has_ui: true`;
- fixação `0.7.24` exata e veto ao pacote `astryx` e a `-g`;
- fluxo da v0.7.24;
- `init` só depois de perguntar e nunca `--user`;
- MCP e `gap-report` público vetados;
- links para os arquivos de referência trocados por leituras do CLI.

Os outros cinco arquivos não foram copiados.
