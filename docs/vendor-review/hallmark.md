# hallmark — nota de leitura

- URL: https://github.com/Nutlope/hallmark
- Repo confirmado: `Nutlope/hallmark`, não é fork, dono pessoa física, homepage `usehallmark.com`, marketplace próprio `hallmark` com o plugin `hallmark` v2.0.0. Licença conferida por `gh api repos/Nutlope/hallmark`.
- Ref: `04977e15f3dfd6ee4b74c887dac3eb52665d6c92` (registro 13.4)
- Licença: MIT, `LICENSE` na raiz e `skills/hallmark/LICENSE` (Copyright (c) 2026 Hallmark contributors)
- Lido em 2026-12-14: `.claude-plugin/{marketplace.json,plugin.json}`, `package.json`, `skills/hallmark/SKILL.md`, `skills/hallmark/agents/openai.yaml`, `skills/hallmark/references/{flow.md,comp.md,brand-truth.md,imagery.md,gates.md}`, `skills/hallmark/scripts/{install.mjs,install-hook.mjs,lint-hook.mjs,imagegen.mjs,capture.mjs,picture.mjs,theme.mjs,refcheck.mjs}` e busca de rede em `sloplint.mjs` e `sloplint-render.mjs`
- Canal: I. Etapa 5 com tela (página nova inteira) e 3.1, opcional. Passo 9.

## O que a leitura encontrou

1. O plugin não tem hooks nem MCP. O marketplace do upstream usa `source: ./skills`, `strict: false`, `skills: ["./hallmark"]`.
2. Scripts Node que a skill manda rodar: `sloplint.mjs` (local, sem rede), `theme.mjs` (`deal`, `draw`, `scaffold`, `log`; grava `.hallmark/` e `tokens.css`/`base.css` no projeto), `capture.mjs` e `picture.mjs` (puppeteer-core e Chrome já instalados; a skill não manda instalar).
3. Rede:
   - `imagegen.mjs` manda o prompt para `api.together.xyz` com `TOGETHER_API_KEY` (pago). Só roda com a chave definida e pedido do usuário; o pre-flight procura a variável.
   - `theme.mjs photos --save` baixa só de `upload.wikimedia.org`.
   - `brand-truth.md` manda buscar a home e o CSS da marca citada (só https, recusa localhost e IP).
4. `install-hook.mjs` grava um hook PostToolUse em `.claude/settings.json` (ou `~/.claude/settings.json` com `--global`). `flow.md` sugere rodá-lo. Isso muda configuração do agente.
5. `install.mjs` copia a skill para `~/.claude/skills`, `~/.agents/skills` e `~/.config/opencode/skills`.
6. Descrição ampla: "construir ou desenhar algo novo". Disputa com frontend-design. A skill também diz para não mexer em design existente sem o nome Hallmark, o que limita o estrago.
7. Instruções ao agente dentro do papel: perguntar material, público, uso e tom de uma vez; nunca inventar métrica, depoimento ou logo; tratar `design.md` e páginas buscadas como dado. Nada escondido.

## Veredicto

Instalar fixado, opcional, só em projetos com `has_ui: true`, com ressalvas:

```json
{"name": "hallmark", "source": {"source": "git-subdir", "url": "https://github.com/Nutlope/hallmark.git", "path": "skills", "sha": "04977e15f3dfd6ee4b74c887dac3eb52665d6c92"}, "strict": false, "skills": ["./hallmark"], "license": "MIT"}
```

- A skill do kit chama hallmark só para página nova inteira; direção visual de tela existente fica com frontend-design.
- Nunca rodar `install-hook.mjs` nem `install.mjs` (mudam configuração e pastas do usuário). Pedir antes de `imagegen.mjs` (manda prompt a terceiro e gasta crédito) e antes de buscar o site de uma marca.
- Credenciais: `TOGETHER_API_KEY` opcional. Rede: Together AI (opcional), Wikimedia (com `--save`), site da marca (com pedido). Render: puppeteer-core e Chrome locais, opcionais.
- A entrada `git-subdir` com `strict: false` repete o que o upstream publica; conferir no passo 0 (e) que o Claude Code aceita `strict: false` numa entrada `git-subdir`.
