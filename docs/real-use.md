# Uso real: o que cada passo já provou e o que falta

Passos 3 a 11 construídos num PR só (2026-12-14), por pedido do dono: um PR, sem PR por card e sem ticket em lugar nenhum, para não gastar minutos de CI. Por isso, nesta rodada, os comandos novos rodaram em seco sobre casos reais do próprio kit, ou contra este branch. O "pronto quando" de 16.2 que depende de calendário ou de pedidos de fora fica listado abaixo como pendente, com o que vai provar.

| Passo | Já provado nesta rodada | Pendente de uso real | O que prova |
|---|---|---|---|
| 0b | b, c, d, g rodados (`docs/step0.md`) | Linear na nuvem (exige ticket de teste: fora por regra do dono) | um `read_card` Linear numa sessão na nuvem, num projeto que usa Linear |
| 3 `standard` | review completo rodado sobre o diff deste PR (seção "Review completo deste PR") | ≥ 2 cards `standard` reais em `released` | dois cards `standard` com eventos de `groom` a `ship --prod` |
| 4 retro | `calibration.py` testado (`tests/calibration.sh`) e rodado sobre os eventos reais dos PRs #3 a #5: `docs/retros/2026-12-14.md` | ajuste de limiar aprovado | a retro seguinte, com os cards `standard`, propõe e o dono aprova (ou recusa) um ajuste |
| 5 Notion + intake | adaptador e conformidade N0–N16 escritos; intake em seco sobre 3 pedidos reais (abaixo) | ≥ 3 pedidos reais roteados, ≥ 1 bug virou card; conformidade Notion | rodar a conformidade numa base de teste do mantenedor; três intakes reais com card ou doc criado |
| 6 upstream | discover, shape, decide (com crítico), breakdown escritos | ≥ 1 feature real de pedido a cards `ready` | um doc Notion indo de `triaged` a `broken_down` com cards ligados |
| 7 posse | handoff e checagem de dono em build e pr | dois cards em paralelo sem push cruzado | dois cards, duas sessões, eventos `owner` diferentes, nenhum push recusado por engano |
| 8 domínio | `domain: glossary` ligado no próprio kit, glossário do kit, lint no gate | — (o kit é um projeto real) | — |
| 9 semana | página publicada com dados reais, marca gravada e mantida depois de republicar (0g) | página usada por uma semana inteira | `/sdd-kit-design:week` rodado no começo e replanejado no meio de uma semana real |
| 10 trilhas especiais | `investigation` em seco sobre um caso real (abaixo); `incident` e RFC escritos | cada trilha usada ≥ 1 vez num caso real | um incidente real, um card `architecture` com RFC aprovado e filhos, uma investigação com card |
| 11 outcome | outcome escrito (métrica manual) | ≥ 1 doc em `measured` | um doc `broken_down` com cards `released` há ≥ 14 dias e a métrica medida |
| 17.7 evals | 1 caso de disparo + 1 de não disparo por comando novo | ≥ 5 + ≥ 5 por skill, ≥ 90% | rodar `claude plugin eval` antes da próxima versão com os casos completos |

## Investigação em seco (passo 10, caso real)

Pergunta: por que o hook de pre-push recusou um push cujos commits não tinham nada de errado?

- Evidência: `.githooks/pre-push` roda `gitleaks git --log-opts=<range>` (só os commits enviados) e, depois, `gitleaks dir .`. O `gitleaks dir` varre a árvore inteira do disco, inclusive arquivos ignorados pelo `.gitignore` (8.30.1 não tem opção para respeitá-lo). Resultados locais de eval, ignorados e nunca commitados, tinham caminhos de máquina e dispararam a regra `local-home-path`.
- Resposta: a varredura de pasta é redundante com a de commits e pega arquivos que nunca saem da máquina.
- Recomendação: tirar a linha `gitleaks dir`, ou trocá-la por uma varredura só dos arquivos rastreados. Toca `.githooks/**`, área de risco: card `standard`.
- Fechamento proposto: reclassificar para `standard` (fica para quando o dono abrir o card).
- Corrigido na 0.5.0: a linha `gitleaks dir` saiu do `.githooks/pre-push`; o hook varre só a faixa de commits enviada.

## Intake em seco (passo 5, pedidos reais)

| Pedido | Origem | Tipo (U2) | Duplicado? | Caminho |
|---|---|---|---|---|
| O hook de pre-push bloqueia push por arquivos ignorados | achado no passo 2 | bug | não | card `captured`; reprodução vira critério; mínimo `standard` (área de risco). Corrigido na 0.5.0 |
| O CI não roda os testes do gate (`tests/*.sh`) | review do PR #4 | melhoria | não | card `captured`; mínimo `standard` (`.github/**`). Corrigido na 0.5.0: CI e gate rodam `tests/run-all.sh` |
| Adaptador GitHub na nuvem só pela REST | teste 0b | melhoria | não | feito neste PR (modo só REST); a conformidade REST fica para uma sessão na nuvem |

Em modo só-PR, os dois primeiros virariam PRs rascunho. Ficaram sem PR nesta rodada, por pedido do dono.

## Review completo deste PR (passo 3, modo `standard`)

Rodado sobre o diff inteiro do branch (166 arquivos, head `50e7036`), com três subagentes independentes que receberam só o card, o diff, um checkout destacado e as regras do repo: um revisor de critérios e regras (com execução dos testes), o `silent-failure-hunter` e o `pr-test-analyzer` do próprio kit.

| Revisor | Achados | Bloqueantes | Veredito |
|---|---|---|---|
| Critérios, regras, correção | 24 | — (4 de segurança: F1, F2, F6, F7) | BLOCKED |
| Falhas silenciosas | 12 | 1 (escape da página da semana) | BLOCKED |
| Cobertura de teste | 14 | 3 (sem teste para os critérios 1, 2 e 5) | BLOCKED |

O que mudou por causa deles:
- Segurança: `discover` não usa mais `last30days` (rejeitada em 13.4); a página da semana escapa `<` como `\u003c` (e U+2028/U+2029); `qa` só sobe o app de PR do próprio repo e autor do time, senão pergunta; o guia do astryx só roda o CLI local (nunca `npx astryx`, que puxaria o pacote de outro dono) e pede antes de adicionar dependência.
- Máquina de estados: rota do RFC de `architecture` (o card fica `in_progress` durante o PR de docs); evento de retro do `standard` é o do `ship --prod`; card de review pós-incidente com rota própria; fechamento do pai `architecture` também quando o último filho é cancelado; `breakdown` grava `proposed: none`; `outcome` passa por `measured`; um evento por execução em `design`, `intake` e no adapter do Notion.
- Scripts: `calibration.py` junta o arquivo local, conta cards e não eventos, usa o evento de classificação, mediana certa, lista blocos malformados; `domain-lint.py` não quebra com valor não escalar, recusa chave desconhecida e exige termos no gate; página da semana não engole falha de gravação.
- Testes: `tests/kit-structure.sh` (comandos de 13.1, cláusula de dados em toda skill, licenças e NOTICE, CC-BY-SA só onde pode, linhas deste arquivo); o CI passa a rodar os testes; par de evals de `domain`; evals de disparo presos ao prefixo do plugin; sete evals de não disparo trocados por pedidos vizinhos de dev.

Validação: os achados foram conferidos no código antes da correção (o do escape com `od -c`). Segunda rodada (validador independente sobre o head corrigido `b12af93`): os 24 achados do primeiro revisor e os grupos dos outros dois conferidos um a um, todos corrigidos menos três parciais; oito problemas novos, um bloqueante (o teste de estrutura acusava o próprio comentário). Tudo corrigido no commit seguinte, menos o que segue pendente:
- ~~evals de não disparo em trivia~~: os dez trocados por pedidos vizinhos de dev (PR seguinte à 0.3.1);
- ~~o teste de estrutura não confere SHA nem a lista de sempre perguntar~~: `tests/kit-structure.sh` agora confere o SHA completo em toda nota de leitura e no NOTICE, e os três itens de sempre perguntar em `tracks.md` e em toda skill que faz deploy em produção (os dois testados também com uma quebra proposital).

Página da semana: o slug da página publicada está em `week.page` na config do usuário, fora do repo, então o próximo `/sdd-kit-design:week` atualiza essa página em vez de criar outra.

## Evals de disparo (17.7, primeira rodada, 2026-12-14)

Rodados pelo dono no `main` da 0.3.0, com `claude plugin eval <plugin> --ablation none`, uma execução por caso.

| Plugin | Casos | Passaram | Custo | Observação |
|---|---|---|---|---|
| `sdd-kit` | 37 | 37 (nota 1,00) | US$ 4,19 | `breakdown-fires`, `review-fires` e `shape-fires` bateram o limite de 3 turnos depois de chamar a skill: a nota conta a chamada, não o fim do trabalho |
| `sdd-kit-design` | 2 | 1 | US$ 0,12 | `week-fires` com nota 0: a skill nunca ficou disponível |

Por que `week-fires` falhou: o sandbox do eval carrega só o plugin testado. O `sdd-kit-design` declara dependência de `sdd-kit`, então o Claude Code o desliga ao iniciar (`plugin_errors`: `dependency-unsatisfied`, "Dependency \"sdd-kit\" is not installed"). Não havia skill `week` na lista, e o modelo foi procurar arquivos. O caso e a descrição estão certos. Para conferir, rodei o mesmo eval com a dependência tirada só na cópia local do manifesto, sem commit: `week-fires` 3 de 3 e `week-ignores` 3 de 3 com a descrição atual.

Consequência: enquanto `claude plugin eval` não carregar dependências, o eval do `sdd-kit-design` só mede o disparo com a dependência tirada localmente, como acima. A dependência fica, porque é o que instala o kit junto com o plugin de design.

## 0.5.0: sem babá e spec hermética

Construída num PR só (2026-12-15), por pedido do dono, a partir da revisão do mesmo dia (`docs/design.md`, "Mudanças da v0.5"). Nenhum card real rodou ainda com o kit: o que segue separa o que existe, o que só os testes provam e o que precisa de uso real.

| O quê | Construído | Provado só por teste | Pendente de uso real | O que prova |
|---|---|---|---|---|
| Card hermético | template único (`reference/card-template.md`), `ready-check.py`, groom, to-tickets e breakdown escrevendo nele | `tests/ready-check.sh` (bom, ruim, ordem, `done_when` vazio, `trivial`) | um breakdown real com todos os cards passando de primeira, ou com o motivo de cada falha | um doc `go` virando cards `ready`/`planned` sem pergunta do downstream depois |
| Plano rastreável | `plan-check.py`, plano com testes de aceite travados, aprovação em lote | `tests/plan-check.sh` (bom, teste travado, ruim, longo) | ≥ 1 plano `standard` real aprovado de manhã | build do mesmo card sem voltar ao design |
| Goldfish | 6 personas EGM, skill `goldfish` com 5 presets | só estrutura (`tests/kit-structure.sh`); nenhuma rodada | custo e tempo do preset `plan` num plano real (estimativa da revisão: ~100–150 mil tokens, 1–2 min); quantos achados o autor aceita | uma linha de custo e tempo nesta tabela |
| Eventos e atores | `events.py` (`parse`, `render`, `state`, `plan-hash`), `authorized_actors` | `tests/events.sh` (autor não autorizado ignorado, bloco malformado, hash normalizado) | leitura de comentários reais re-renderizados pelo Linear e pelo GitHub | o `plan-approved` de um card Linear casa o hash depois da re-renderização |
| Modo sem babá | `flow --unattended`, `run-state.sh`, motivos de `blocked`, orçamentos, `status --digest` | `tests/stop-guard.sh`, `tests/hard-gate.sh`, `tests/project-config.sh` | a primeira execução sem babá num card real, de `planned` a `delivered`; depois 3 a 5 cards | intervenções humanas por card entre `planned` e `delivered` (meta 0, `docs/design.md` 19) e motivos dos `blocked` |
| Hooks | Stop (`stop-guard.sh`), PreToolUse (`hard-gate.sh`) | testes dos dois scripts com JSON de hook simulado | os hooks carregados pelo Claude Code numa sessão real (plugin instalado) | o Stop segurando uma sessão com `done_when` vermelho; o PreToolUse negando o deploy de produção |
| Merge | `wait_ci`, `set_pr_draft`, `merge_pr` idempotente, `enqueue_merge`, `merge_authorizations` | conformidade escrita, não rodada | fila de merge num repo que usa fila; `merge_authorizations` lida de uma sessão na nuvem | um merge pela fila com o comentário de aprovação citando a entrada e o SHA |
| Convenções do repo | `branch_format`, `pr_title_format`, `pr_body_refs`, `merge` | schema e exemplos inválidos no CI | um repo com CI que confere branch e título | o primeiro PR do kit passando nesse CI sem ajuste à mão |
| Adaptadores | operações novas no CONTRACT, Linear, GitHub (REST), Notion, `none` | — | conformidade do Linear com as operações novas (`whoami`, `actor_permission`, `ensure_label`), numa equipe de teste | relatório de conformidade anexado |
| Config com host | `projects/<host>/<dono>/<repo>.yml`, `--repo-key`, migração do caminho 0.3.x, falha alta sem babá | `tests/project-config.sh` | migração de uma config 0.3.x real | o aviso de migração e o `mv` sugerido funcionando |
| Evals | um par de disparo e não disparo para `goldfish` e `status` | — | ≥ 5 + ≥ 5 em `build`, `pr`, `review`, `ship`, `accept` (17.7) | `claude plugin eval` com ≥ 90% por skill |

## 0.7.0: acompanhamento do PR, decisões registradas e retro de PR

| Peça | Construído | Testado localmente | Pendente de uso real | O que prova |
|---|---|---|---|---|
| Vigia do PR | `pr_follow.py`, `run-state.sh follow-*`, hooks SessionStart e Stop | `tests/pr-follow.sh`, `tests/pr-follow-hooks.sh`, com `gh` simulado | uma rodada de comentários de um revisor de verdade | a sessão acordando com a rodada e, depois de fechada e reaberta, o lembrete na tela |
| Vereditos | skill `follow` | sete casos `evals/follow-*`, uma execução por caso | vereditos num PR com revisor de fora | paradas gravadas no card com o tipo e a origem que o usuário confirma |
| Decisões registradas | `record-check.py`, etapa `pr` | `tests/record-check.sh` | um PR com desvio do RFC | o revisor achando o desvio pelo link, sem perguntar |
| Retro de PR | `pr-retro.py`, `/sdd-kit:retro pr <n>` | `tests/pr-retro.sh` | três PRs mergeados com retro, um deles direto no GitHub | a retro de cadência lendo as três e mostrando uma lição repetida |
