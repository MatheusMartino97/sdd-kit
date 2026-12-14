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

## 0b (não bloqueante): rodado em 2026-12-14

| # | Experimento | Resultado | Consequência no desenho |
|---|---|---|---|
| b | Plugin visível numa sessão na nuvem | passa. Mecanismo: marketplace `MatheusMartino97/sdd-kit` adicionado em claude.ai/customize (aba Plugins, Add → Add marketplace) e plugin instalado na conta; só uma sessão aberta **depois** da instalação carrega as skills (uma sessão anterior mostrou zero `sdd-kit:`). Confirmação do dono numa sessão nova | D1 vale. README: instalar na conta e abrir sessão nova |
| c | `read_card` na nuvem (modo só-PR: ler o PR #5) | passa só pela REST: `gh api repos/<dono>/sdd-kit/pulls/5` devolveu `{"number":5,"state":"closed",...}` depois de anexar o repo à sessão com escrita. `gh pr view` falha: `HTTP 403: GitHub GraphQL is not available from Claude Code sessions` | adaptador GitHub precisa de caminho só REST na nuvem (ver abaixo) |
| d | `gh auth status` na nuvem | falha: `The token in GH_TOKEN is invalid`; mesmo assim as chamadas REST pelo proxy da sessão funcionam | o requisito `code_host_auth` na nuvem se confere com uma chamada REST (`gh api repos/<repo>`), não com `gh auth status` |
| g | Marca sobrevive à republicação | passa com a capacidade `db` do artefato: marca `marks/card-1 {done:true}` gravada, página republicada (versão nova), `db_get` devolveu a marca intacta (versão 1). `localStorage` também sobrevive, mas só no navegador de quem marcou | 8.2: a semana guarda marcas no `db` do artefato; `read_page_state` = ler o `db` |

### Consequência para o adaptador GitHub (nuvem)

Na nuvem, toda operação vai pela REST (`gh api`), nunca por `gh pr view|create|merge|ready|edit` (GraphQL bloqueada). Rascunho e pronto para revisão usam as rotas `ccr` do proxy (`POST /repos/{o}/{r}/pulls/{n}/ccr/ready_for_review`, `.../ccr/convert_to_draft`). Detecção: `gh api graphql -f query='{viewer{login}}'` responde 403 → modo REST. Escrito em `adapters/github/ADAPTER.md` (seção "REST-only mode").
