# frontend-design — nota de leitura

- URL: https://github.com/anthropics/claude-plugins-official/tree/c976f697a0dd0ea98e9836908c6954f490674239/plugins/frontend-design
- Ref: `c976f697a0dd0ea98e9836908c6954f490674239` (registro 13.4; versão do plugin `1.1.1`)
- Licença: Apache-2.0, `plugins/frontend-design/LICENSE` e `plugins/frontend-design/skills/frontend-design/LICENSE.txt` (mesmo texto; sem NOTICE no upstream)
- Lido em 2026-12-14: `.claude-plugin/marketplace.json` (entrada `frontend-design`), `plugins/frontend-design/{.claude-plugin/plugin.json,README.md,LICENSE}`, `plugins/frontend-design/skills/frontend-design/{SKILL.md,LICENSE.txt}`
- Canal: I (marketplace oficial). Etapa 5 com tela e 3.1, opcional. Passo 9.

## O que a leitura encontrou

1. Só texto: um `SKILL.md` e o `plugin.json`. Sem scripts, hooks, MCP, rede ou chaves.
2. A descrição no SHA lido mudou em relação ao registro: agora fala em "direção visual intencional ao construir UI nova ou remodelar uma existente". Dispara em qualquer trabalho de tela, e disputa com hallmark e astryx.
3. Instruções ao agente, todas dentro do papel: confirmar com o cliente o assunto do produto, usar a memória do usuário como pista, planejar tokens antes de codar, tirar screenshots para autocrítica. Nada escondido.
4. O marketplace oficial acompanha o HEAD: instalar `frontend-design@claude-plugins-official` não fixa versão. A fixação vem de uma entrada no marketplace do kit com `git-subdir` e SHA (formato já usado por 99 entradas do marketplace oficial).

## Veredicto

Instalar fixado, opcional, só em projetos com `has_ui: true`:

```json
{"name": "frontend-design", "source": {"source": "git-subdir", "url": "https://github.com/anthropics/claude-plugins-official.git", "path": "plugins/frontend-design", "sha": "c976f697a0dd0ea98e9836908c6954f490674239"}, "license": "Apache-2.0"}
```

- Papel no kit: direção visual (etapa 5 com tela, 3.1). A skill do kit chama pelo nome; página nova inteira fica com hallmark, componentes com astryx.
- Credenciais: nenhuma. Rede: nenhuma além do clone na instalação.
