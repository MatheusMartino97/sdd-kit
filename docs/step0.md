# Passo 0: prova de distribuição

Rodado em 2026-12-14 com Claude Code 2.1.339 (Linux). Repositório mínimo: `.claude-plugin/marketplace.json`, `plugins/sdd-kit/.claude-plugin/plugin.json`, skill `ping` (sai no passo 1), `LICENSE`, `.gitleaks.toml`, `.githooks/pre-push`, `.github/workflows/ci.yml`.

Nome do marketplace: `sdd-kit-marketplace`. O nome de plugin `sdd-kit` já existe em outros marketplaces públicos; o id `sdd-kit@sdd-kit-marketplace` é único, e o dono decidiu manter o nome (2026-12-14).

## 0a (bloqueante): verde

| # | Experimento | Resultado | Consequência no desenho |
|---|---|---|---|
| a | `claude plugin marketplace add <pasta>` + `claude plugin install sdd-kit@sdd-kit-marketplace`; `claude -p "/sdd-kit:ping"` | passa: respondeu `sdd-kit pong 0.0.1` | D1 vale |
| e | `plugin.json` com `"dependencies": ["dep-probe"]`, marketplace de teste descartável | passa: `install` trouxe `+ 1 dependency: dep-probe` | Q1 respondida: sim. Limites: versão por faixa semver resolvida em tags `<plugin>--v<versão>` (não por SHA); dependência de outro marketplace exige `allowCrossMarketplaceDependenciesOn` no `marketplace.json`. Fixação das (I) por SHA: o `marketplace.json` do kit relista o plugin de terceiro com `source: {source: github, repo, sha}` e o `sdd-kit` depende dele pelo nome curto. O fallback de 12.2 (linhas impressas) fica só para o que não é plugin (npm, binário) |
| f | `claude plugin eval plugins/sdd-kit --ablation none` com um caso de disparo e um de não disparo para `ping` | passa: 2/2, score 1.00, US$ 0,10 | Formato: `<plugin>/evals/<caso>/prompt.md` + `graders/*.md`. Os evals moram dentro do plugin (`plugins/sdd-kit/evals/`), não em `evals/` na raiz (ajuste ao 15.2). Grader de não disparo precisa de `arm: both` |
| h | `/simplify` e `/security-review` num diff de teste | passa: os dois rodam. `/security-review` exige `origin/HEAD` (`git remote set-head origin -a`) | o build confere `origin/HEAD` antes de chamar |
| — | Leitura das (I) da v1 | agent-browser lido: instalar fixado com ressalvas (`docs/vendor-review/agent-browser.md`). unslop, teach, 21st: candidatos achados, nenhum identificado como "o" pedido | ficam fora da v1 (Q5) |

Candidatos de Q5 (só registro, nada lido nem copiado): unslop → `0design/unslop-skill` (licença "other"), `SalvatoreCampagnese/unslop-skill` (MIT), outros; teach → nenhum repo claro com esse nome; 21st → `21st-dev/magic-mcp` (ISC), `21st-dev/skill` e `21st-dev/claude-code-plugin` (Apache-2.0).

## Guardas desde o primeiro push (D30)

- gitleaks 8.30.1 (sha256 do tarball conferido) no `pre-push` e no CI; regras extras para e-mail, telefone BR e caminho de máquina com usuário. Testado: as três regras disparam num arquivo de teste fora do repo.
- Push protection e secret scanning do GitHub ligados antes do primeiro push.

## 0b (não bloqueante): espera o dono

| # | Experimento | Estado |
|---|---|---|
| b | Plugin visível numa sessão na nuvem | espera instalação na conta (claude.ai/customize/plugins). A doc diz: plugin instalado na máquina não vai para a nuvem; `extraKnownMarketplaces` do `.claude/settings.json` do projeto não é lido na nuvem |
| c | `read_card` na nuvem | espera a sessão na nuvem |
| d | `gh auth status` na nuvem | espera a sessão na nuvem |
| g | Marca de artefato sobrevive à republicação | não testado ainda (passo 9 depende) |
