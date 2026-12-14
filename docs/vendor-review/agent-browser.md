# agent-browser — nota de leitura

- URL: https://github.com/vercel-labs/agent-browser
- Ref lida: `d0f06133e8e30f699c6ac7d435e4dd04c899beea` (registro 13.4). A ref a fixar é a tag `v0.45.0` = `f0a98351ec920bd826b22c98dacf8414f04b9832`, porque o `package.json` no SHA lido diz `0.45.1`, que não existe no npm (último publicado: `0.45.0`).
- Licença: Apache-2.0, `LICENSE` na raiz (conferido com `gh api repos/vercel-labs/agent-browser`).
- Lido em 2026-12-14: `.claude-plugin/marketplace.json`, `skills/agent-browser/SKILL.md`, `package.json`, `scripts/postinstall.js` (chamadas de rede e exec).
- Canal: I (instalado, não copiado). Etapa 8, opcional.

## O que a leitura encontrou

1. O plugin é só um ponteiro. O `SKILL.md` manda rodar `agent-browser skills get core`: o conteúdo real vem do CLI instalado pelo npm, não do commit do plugin. Fixar o SHA do plugin não fixa o texto que o modelo lê; o que fixa é a versão do npm.
2. Instalação com rede: `npm i -g agent-browser` roda um `postinstall` que baixa um binário nativo da release no GitHub; `agent-browser install` baixa o Chrome.
3. Descrição agressiva: pede para ser preferido a qualquer outra automação de navegador e cobre Slack (inclusive mandar mensagem), Electron e nuvens. Disputa todo pedido com navegador.
4. Nenhuma instrução escondida dirigida ao agente fora do papel declarado; nenhum envio de dado do usuário a terceiros no `postinstall` (só download da própria release).

## Veredicto

Instalar fixado no passo 3, opcional, com ressalvas:

- npm `agent-browser@0.45.0` exato (integridade `sha512-lzdtbRwTthLy/2FyxYBWpiI7rg6CGojoVjym1UP59hWwdTYDGSO13XwzQiEvYaInvDstHmNC5UBW7rXp6vMXMA==`), plugin na tag `v0.45.0`.
- A skill de QA do kit chama só os comandos de navegador e nunca as skills `slack`, `vercel*` ou `agentcore` (mensagem a pessoa real e nuvem de terceiro ficam fora).
- Habilitar só em projetos com `has_ui: true`.
