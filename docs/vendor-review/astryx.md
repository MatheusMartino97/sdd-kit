# astryx (oficial) — nota de leitura

- URL: https://github.com/meta/astryx
- Ref: tag `v0.7.24` (tag leve) = `43ab38621760cc135389f1e5ebfffaea134e4026`. O npm já tem `0.7.25` como `latest`; a fixação fica em `0.7.24`.
- Licença: MIT, `LICENSE` na raiz (Copyright (c) 2026 Meta Platforms, Inc.)
- Lido em 2026-12-14: `.claude-plugin/marketplace.json`, `.agents/plugins/marketplace.json`, `plugins/astryx/{.claude-plugin/plugin.json,.codex-plugin/plugin.json,README.md,skills/astryx/SKILL.md}`, `packages/cli/{package.json,README.md,scripts/postinstall.mjs}`, `packages/core/scripts/postinstall.mjs`, `packages/cli/clients/cli/commands/` (lista e `init`), `packages/cli/foundation/agent-docs/`, `packages/cli/api/gap-report/gap-report.mjs`, busca de `fetch` em todo `packages/cli`; metadados do npm de `astryx`, `@astryxdesign/cli` e `@astryxdesign/core`
- Canal: I. Etapa 5 com tela (componentes), opcional. Passo 9.

## O que a leitura encontrou

1. O plugin é só um ponteiro, como o agent-browser: uma skill curta que manda usar o CLI `astryx`. O conteúdo real vem do CLI instalado. Fixar o plugin não fixa o texto; o que fixa é a versão do `@astryxdesign/cli`.
2. Instruções ao agente que o kit não aceita:
   - `npm i -g @astryxdesign/cli` sem versão quando o comando falta;
   - `astryx init`, que grava um bloco gerenciado em `AGENTS.md` e no `CLAUDE.md` do projeto (arquivos de instrução);
   - `init --user`, que grava `~/.agents/skills/astryx` com links nas pastas de skills de outros agentes.
3. Instalação npm: `postinstall` de `cli` e `core` só imprime um lembrete de rodar `init`. O CLI global baixa o Core uma vez em segundo plano (fora de CI).
4. Rede do CLI:
   - checagem de versão no registro npm (desliga com `NO_UPDATE_NOTIFIER` ou `CI`);
   - `blog` lê `astryx.atmeta.com`;
   - `theme` baixa arquivo `.tgz` de URL https dada;
   - render de página baixa imagens https citadas, sem cookies;
   - `gap-report` abre issue pública no GitHub pelo `gh`, só com `--confirm-public` ou `--to`.
   Sem telemetria encontrada.
5. Servidor MCP hospedado em `astryx.atmeta.com/mcp` e `astryx mcp` local (stdio). Nenhum é ligado pelo plugin.
6. O pacote npm `astryx` (sem escopo) é de outra pessoa (`latest` 0.0.0, sem repositório): nunca instalar. Os da Meta são `@astryxdesign/*`, repositório `meta/astryx`; `0.7.24` publicado (`@astryxdesign/cli` integridade `sha512-WDx0lMrqvbFpkOAXRi2yKcCz8cnMWj0UyMInjzaZD8ymyorADqTzwtpVi4BDwzp3wZuzFZkmQokBT+ATl5Do7w==`; `@astryxdesign/core` `sha512-rFW+zVLO7tYDgvpGKZXfSkkvKnRral55aJZ+NT0e5Wpj2UyiQacw055EVqsfIplTttQDQRKB53YyEG+3lYuhFA==`).
7. Descrição ampla: qualquer trabalho de UI. Disputa com frontend-design.

## Veredicto

Instalar fixado, opcional, só em projetos com `has_ui: true` que usam ou escolheram Astryx, com ressalvas:

```json
{"name": "astryx", "source": {"source": "git-subdir", "url": "https://github.com/meta/astryx.git", "path": "plugins/astryx", "ref": "v0.7.24", "sha": "43ab38621760cc135389f1e5ebfffaea134e4026"}, "license": "MIT"}
```

- O CLI entra como dependência de desenvolvimento do projeto, `@astryxdesign/cli@0.7.24` exato, com lockfile; nunca `-g`, nunca o pacote `astryx`.
- O guia copiado (`astryx-guide`, mesmo papel) traz as regras do kit: `astryx init` só depois de perguntar (muda arquivo de instrução), nunca `init --user`, nunca MCP, nunca `gap-report` público.
- Credenciais: nenhuma (`gh` só no `gap-report` público, vetado). Rede: registro npm e, sob pedido, `astryx.atmeta.com`.
