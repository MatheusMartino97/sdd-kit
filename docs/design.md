# sdd-kit: documento de desenho

Estado: v2.3, 2026-12-15 (v2.3 = kit 0.5.0: modo sem babá e spec hermética, D31–D40; desvios em "Mudanças da v0.5" no fim da seção 16. v2.2: passos 3–11 construídos num PR só; resultados do 0b; desvios registrados em "Mudanças da v2.2" no fim da seção 16. v2.1: modo só-PR, `tracker: none`, decidido pelo dono no passo 2).

Antes: v2, 2026-12-14. Resolve a revisão da v1 (8 bloqueantes, 18 maiores, 20 menores; rastreio no Apêndice A). Decisões do dono mantidas; as escolhas novas da v2 foram aceitas pelo dono em 2026-12-14. Nada criado no GitHub ainda.

Mapa v1 → v2: o upstream (antiga 14) veio para antes do downstream; estados (5) e contrato dos adaptadores (10) são seções novas; a antiga 10 virou D18–D23; a antiga 9 virou a 13.

## 1. Problema, objetivo e escopo

### 1.1 Problema

- O fluxo de desenvolvimento com agentes hoje depende de regras pessoais espalhadas, que não viajam entre máquinas, projetos e sessões na nuvem.
- Todo pedido paga a mesma burocracia, ou nenhuma: correção de texto e mudança de contrato passam pelo mesmo caminho.
- Ideia, compromisso de construir e código vivem misturados no tracker.

### 1.2 Objetivo

Um kit de skills, público e instalável, que cobre o fluxo inteiro (upstream U1–U7: intake, triagem, discovery, definição, decisão, quebra, resultado; downstream 2–11: grooming, planning, semana, desenho, execução, PR, review, QA, entrega, aceite, retro), funciona igual em qualquer máquina e projeto, e escala a burocracia com o tamanho e o risco de cada pedido.

Desde a 0.5.0, o objetivo de operação é explícito: o humano planeja o upstream de manhã, com o agente (decisões, card, plano, aprovação em lote); o downstream executa as specs prontas (`planned`) sem babá, do build ao merge na branch de integração; os limites duros (produção, mensagem a pessoa real, segredo ou credencial) e o aceite ficam sempre com o humano, em qualquer modo (D31). Toda parada do modo sem babá vira um `blocked` com motivo no card, lido na manhã seguinte (`/sdd-kit:status --digest`).

### 1.3 Escopo da v1 e depois

| Entra na v1 (passos 0–4 da seção 16) | Depois da v1 (passos 5–11 ou pós-1.0) |
|---|---|
| Distribuição, config, adaptadores Linear + GitHub + deploy por comando | Adaptador Notion e upstream (passos 5–6, desenho provisório) |
| `/sdd-kit:flow` com `trivial`, `fix`, `standard` | Sessões paralelas com posse de branch (passo 7) |
| groom, design (plano curto), build, pr, review, qa, ship, accept, plan-cycle, retro | DDD (passo 8), `sdd-kit-design` e semana (passo 9) |
| Uso solo do mantenedor; sem garantia de contrato antes da 1.0 | `architecture`, `investigation`, `incident` (passo 10); outcome (passo 11) |
| Licenças, scanner de segredo e evals desde o passo 0 | Itens 1 (camada completa), 5, 6, 8 da seção 17 (pós-1.0) |

O upstream (seção 6) e o DDD estratégico (seção 14) são "desenho provisório": decididos, revistos depois do passo 6 com pedidos reais.

### 1.4 Não-objetivos

- O ambiente portátil (repositório privado com `~/.claude` e script de instalação). Projeto vizinho; o kit só precisa ser instalável sem ele.
- Substituir o tracker, a ferramenta de documentos ou o CI: o kit lê e escreve neles por adaptador.
- Adaptador de arquivo local para cards (D12). O modo só-PR (`tracker: none`) não é arquivo local: o card é o próprio PR.
- Executar deploy de produção sem pergunta, mandar mensagem a pessoa real ou mexer em segredo sem pergunta, em qualquer trilha.
- Ser metodologia completa concorrente (superpowers, feature-dev): delas entram só peças (13.3).
- Portabilidade total entre agentes: só o `.sdd-kit.yml` independe do agente; skills e comandos nativos são do Claude Code (M-16).
- Chief of staff (agenda geral, e-mail, prioridades fora do desenvolvimento): fica fora; a semana (8.2) cobre só cards.

## 2. Decisões

| # | Decisão | Motivo | Alternativa rejeitada |
|---|---|---|---|
| D1 | Repositório público `sdd-kit` na conta pessoal do GitHub, publicado como marketplace de plugins do Claude Code | Uma fonte versionada, instalável local (`claude plugin install`) e na conta do claude.ai (sessões na nuvem; mecanismo confirmado no passo 0 b) | Repo privado (não serve a outros devs); pacote npm (fora do mecanismo de plugins) |
| D2 | Dois plugins: `sdd-kit` (etapas e ferramentas de fluxo) e `sdd-kit-design` (ferramentas de interface) | Descrições de skills competem por cada pedido; design só se liga em projetos com tela | Um plugin só (UI disputa todo pedido); um plugin por etapa (instalação pesada) |
| D3 | Nada de empresa, cliente, segredo, caminho de máquina ou dado pessoal no repositório | É público. O que é de cada projeto vem do próprio projeto em tempo de execução | — |
| D4 | O fluxo completo (U1–U7 e 2–11, seção 3) é o teto; cada pedido percorre uma trilha (seção 4) | Correção simples não paga a burocracia de uma mudança de arquitetura | Fluxo único para tudo |
| D5 | Classificação híbrida: regras duras definem o mínimo, o agente escolhe dali para cima e justifica | Regras pegam o risco óbvio; julgamento pega a nuance | Só regras (perde nuance); só agente (perde o risco óbvio) |
| D6 | O usuário confirma a classificação com um clique; padrão: sempre (configurável por usuário: `always` ou `risky`, 11.2) | Controle sem custo; cada troca vira dado de calibração | Sem confirmação |
| D7 | Ponto de entrada `/sdd-kit:flow <card>` que roteia, e cada etapa também existe como comando avulso. Exceções: U2 roda dentro do `/sdd-kit:intake`; 5→6 roda dentro do `/sdd-kit:build`; 9b é `/sdd-kit:ship --prod` | Não precisa lembrar a ordem e ainda dá para entrar direto numa etapa | Só roteador; só comandos avulsos |
| D8 | Uma sessão por papel; um dono por branch; review e QA só leem por padrão; worktree limpa ao fechar o PR | Review independente de verdade e nenhuma corrida de push | Sessão única que faz tudo; várias sessões com push livre |
| D9 | Lição do projeto vai para o repo do projeto; lição do kit vira issue no `sdd-kit`, aberta pelo usuário a partir de um rascunho local revisado (17.2); vault pessoal só como cópia opcional | O kit melhora para todos; o projeto guarda o que é dele; nada da empresa sai sem revisão | Tudo no vault pessoal |
| D10 | Desacoplado da ferramenta de card e da hospedagem de código: operações genéricas, estados do kit, adaptadores, config por projeto | Trocar Linear por ClickUp não mexe no fluxo | Skills que chamam a API da ferramenta |
| D11 | Primeiros adaptadores: Linear (cards) e GitHub (código, PR, CI) | É o que está em uso. Adaptador sem caso real é abstração sem teste | Vários adaptadores de uma vez |
| D12 | Todo projeto tem ferramenta de card, ou usa o modo só-PR (`tracker: none`): o PR é o card, sem ticket em lugar nenhum (decidido 2026-12-14, passo 2) | Projeto pessoal sem tracker não pode criar ticket; o PR já guarda corpo, estado e comentários | Cards em markdown no repo |
| D13 | Cada skill declara o que precisa do ambiente; o `/sdd-kit:flow` confere antes de começar | Funciona local, na VM ou na nuvem sem quebrar no meio | Descobrir a falta no meio da etapa |
| D14 | Skills escritas para IA, não para humano: imperativas, estruturadas, sem prosa de enfeite, sem passar pelo humanize | Quem lê a skill é o modelo | — |
| D15 | O planejamento pessoal da semana é uma etapa do kit (3.1), com saída numa página interativa feita com as regras do `sdd-kit-design` | O ciclo diz o que entra; a semana diz quando e por quem | Planejar a semana fora do kit |
| D16 | Público para outros devs: toda preferência pessoal vira configuração com padrão (seção 17) | O kit é um produto, não um conjunto de regras pessoais | Kit pessoal |
| D17 | Upstream separado do downstream; os documentos do upstream vivem na ferramenta de documentos do dono da ideia, via adaptador (primeiro: Notion, formato PRD), nunca no tracker nem no repositório de código | Ideia não é compromisso de construir; o dado fica com o dono da ideia | PRD no repo; PRD como card |
| D18 | Comandos sempre no espaço de nomes `/sdd-kit:<etapa>`; plugins `sdd-kit` e `sdd-kit-design` (decidido 2026-12-14) | `sdd` sozinho colide; evita colisão com `/review`, `/ship`, `/qa` | Comandos sem prefixo |
| D19 | Terceiros: híbrido; copiar e adaptar as pequenas, instalar fixadas as grandes (decidido 2026-12-14; registro em 13.4) | Pequenas moldam o fluxo; grandes têm manutenção própria | Copiar tudo; instalar tudo |
| D20 | Config do projeto em YAML com JSON Schema publicado (decidido 2026-12-14; campos em 11.1). Desde a 0.3.2 o arquivo não precisa estar no repo: `~/.config/sdd-kit/projects/<host>/<dono>/<repo>.yml` serve (com host desde a 0.5.0, D40), e sem arquivo o kit deriva o modo só-PR (11.1) | Independe do agente; validável | `package.json`, TOML |
| D21 | Calibração em comentário estruturado no card, via adaptador (decidido 2026-12-14; formato em 4.6) | O dado fica com o card | Banco próprio do kit |
| D22 | Idioma: skills, adaptadores, schema e README em inglês; saída segue `language`; regras do projeto prevalecem (decidido 2026-12-14) | Público global; saída no idioma do projeto | Tudo em pt-BR |
| D23 | Versão semântica no manifesto, tag no git e `CHANGELOG.md` curto (decidido 2026-12-14) | Contrato público e calibração por versão | Sem versão |
| D24 | Trilhas com identificadores fixos, em faixas, com ordem de rigor (4.1) | Calibração e schema precisam de um nome guardado; "acima" precisa de ordem | Seis trilhas numa escala só |
| D25 | Produção: `/sdd-kit:ship --prod` (9b) depois do aceite, sempre com pergunta; Incidente vai direto a 9b | Nenhuma etapa fazia o deploy que a regra de sempre perguntar guarda | Etapa nova "release" com comando próprio |
| D26 | Verdade do estado do kit: o último bloco de evento `sdd-kit:event` nos comentários do card; o estado da ferramenta é projeção (5.3) | Ferramentas com menos estados que o kit não perdem informação | Exigir que toda ferramenta tenha os 11 estados |
| D27 | DDD desligado por padrão (`domain: off`) | Todo repo começa sem `docs/domain/`; o fluxo não pode depender dele | DDD obrigatório |
| D28 | Independência de review e QA é um contrato de entrada (9.2), não um tipo de sessão | Funciona com subagente, `claude -p` ou sessão do app | Só sessão do app desktop |
| D29 | `find-skills` não entra | Instala via `npx skills add`, o que a regra de leitura antes de instalar proíbe | Instalar só para busca |
| D30 | Scanner de segredo: gitleaks com versão fixa, em pre-push e no CI, mais push protection do GitHub, desde o passo 0 | O repo é público a partir do passo 0 | Só leitura humana |
| D31 | Modo sem babá: `autonomy: unattended` na config do usuário + uma entrada `merge_authorizations` (`{repo: <host>/<dono>/<repo>, target, granted, words}`) para o repo e a branch alvo; só o usuário grava a entrada (o kit oferece e mostra antes); nunca vale para produção (0.5.0) | A aprovação da manhã (card e plano) passa a cobrir build → PR → review → CI → merge; uma autorização gravada vale em sessão nova e na nuvem, e não some com a conversa | Autorização só em palavras na sessão (morre com ela); modo sem babá ligado na config do projeto (vira política do time, não escolha de quem roda) |
| D32 | Estado `planned` (prontidão passou e, em `standard`, plano aprovado: o build pode começar) e `blocked` em uso, sempre com `reason` de um enum (`hard_gate`, `retry_budget`, `spec_contradiction`, `missing_requirement`, `scope_change`, `risk_area`, `needs_decision`, `ci_timeout`, `merge_conflict`, `external_down`) e uma linha `detail` | O downstream precisa saber o que pode executar sem perguntar, e a manhã precisa de escalação como dado, não como conversa ([Anthropic, 2026-03-24](https://www.anthropic.com/engineering/harness-design-long-running-apps)) | Reusar `ready`/`in_cycle` para "plano aprovado"; parar com texto livre na conversa |
| D33 | Blocos de evento lidos e escritos só por `scripts/events.py`, e só de autores autorizados (`authorized_actors`; padrão: `whoami` + quem tem escrita no repo) | Qualquer um comenta num PR ou card: bloco sem filtro é estado, dono ou aprovação forjável; um parser só acaba com as leituras divergentes em prosa | Cada skill descrever o parsing em prosa; aceitar qualquer autor |
| D34 | Um template único de card (`reference/card-template.md`, com `done_when`) e checagem determinística antes do LLM: `ready-check.py` no card e `plan-check.py` (rastreio critério → passo → teste) no plano; o goldfish vem depois, nunca no lugar | Spec checada por máquina antes de começar ([Spec Kit](https://github.github.io/spec-kit/reference/agentic-sdd.html), [OpenSpec](https://github.com/Fission-AI/OpenSpec) `validate --strict`, critérios EARS do [Kiro](https://kiro.dev/docs/specs/correctness/), "done when" com comandos das [ExecPlans do Codex](https://developers.openai.com/cookbook/articles/codex_exec_plans)); revisores LLM acham ~47% dos problemas de requisito que um especialista acha ([arXiv 2609.03230](https://arxiv.org/abs/2609.03230)) e humanos revisam pior com ajuda de LLM ([arXiv 2608.21298](https://arxiv.org/abs/2608.21298)) | Quatro templates divergentes; "pronto" afirmado por quem escreveu o card; só revisão por LLM |
| D35 | Goldfish: subconjunto copiado do Elephant-Goldfish Model (6 personas em `agents/egm-*.md`, Apache-2.0) e skill `/sdd-kit:goldfish` com presets `card`, `plan`, `rfc`, `breakdown`, `prd`; cada revisor é subagente novo que só recebe o documento | O único revisor de contexto limpo do upstream olhava produto, não construtibilidade; o que o goldfish compra é achar contexto que falta, não tirar viés ([EGM](https://github.com/google/elephant-goldfish-model)) | Instalar o plugin EGM (skills com `disable-model-invocation: true`, o kit não as chama); revisão no contexto do autor |
| D36 | Níveis do ponytail por etapa: `ultra` no groom (cortes viram proposta de escopo), `full` no plano e no build (limitado ao plano aprovado), linha de minimalidade no review; `lite` sai do uso do kit | O `lite` criava parada no meio do build; cortar escopo é decisão da manhã. Benchmark do autor: −53% de linhas, testes mantidos em 98% ([ponytail](https://github.com/DietrichGebert/ponytail)); estudo independente: prompt de minimalidade corta excesso sem mudar resolução, mas corta teste não pedido ([arXiv 2612.04613](https://arxiv.org/abs/2612.04613)), por isso nunca corta teste do plano | `lite` em `standard` (pergunta no meio do build); ponytail só no build |
| D37 | Perguntas de planejamento: uma decisão por mensagem, formato 1-3-1 (problema; três opções; uma recomendação), prefixo `Decisão k de n`, teto `planning.max_decisions` (padrão 7); acima do teto, `Assumido:` para aprovação em lote | Lição do dono (39 perguntas soltas num card); o contador mostra quanto falta; substitui as rodadas agrupadas de até 3 | Rodadas agrupadas sem teto; perguntas sem contagem |
| D38 | Travas por hook, não por prompt: Stop (`stop-guard.sh`) só deixa a sessão sem babá terminar com todo comando `done_when` verde no head ou com parada gravada (máx. 5 bloqueios); PreToolUse (`hard-gate.sh`) nega deploy de produção, `gh secret`, `ship --prod`, `accept` e ferramentas de mensagem | Um "não mexa" no prompt não segurou o agente no caso Replit ([2025-07](https://www.theregister.com/2025/07/21/vibe_coding_service_replit_deleted_production_database/)); quem decide que terminou é o harness, não o modelo ([Anthropic, 2025-11-26](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents)) | Regra escrita na skill; o modelo declarar "pronto" |
| D39 | Testes de aceite travados: os do plano levam hash na aprovação; o review reprova diff que os edita; spec × teste travado em desacordo → `blocked: spec_contradiction`, nunca editar o teste | Modelos editam teste para passar tarefa impossível, e uma instrução de parar derruba isso ([ImpossibleBench, 2025-10](https://arxiv.org/abs/2510.20270)) | Confiar que o build não mexe no teste |
| D40 | Convenções do repo por config: `branch_format`, `pr_title_format`, `pr_body_refs`, `merge` (`method`, `queue`, `target`); ausentes, o flow lê o `AGENTS.md`/`CLAUDE.md` e propõe uma vez. Config do usuário por projeto em `projects/<host>/<dono>/<repo>.yml`; no modo sem babá, config derivada falha alto (`blocked: missing_requirement`) | Repo com CI que confere branch e título recusaria o kit no primeiro PR; PR pequeno e CI verde pesam no merge ([MSR'26, arXiv 2601.15195](https://arxiv.org/abs/2601.15195)); dois hosts com o mesmo `dono/repo` não podem dividir o arquivo; config derivada em silêncio roda sem áreas de risco | Formato fixo `sdd-kit/<card>-<slug>` e squash direto; caminho sem host; derivar em silêncio |

## 3. O fluxo (teto)

### 3.1 Upstream (pedido cru → cards prontos ou decisão de não fazer)

| # | Etapa | Comando | Entra | Sai | Decide |
|---|---|---|---|---|---|
| U1 | Intake | `/sdd-kit:intake` | Ideia, pedido de cliente, relato de bug, conversa, transcrição | Pedido normalizado: origem, quem pediu, o que pediu, o que se sabe | agente |
| U2 | Triagem | `/sdd-kit:intake` | Pedido | Tipo, escala, duplicados (`search_cards`, `search_docs`), contexto (se `domain` ≠ `off`) | usuário (um clique) |
| U3 | Discovery | `/sdd-kit:discover` | Doc `triaged` | Problema: quem sofre, evidência (barra por tipo e por quem pediu, definida em `reference/spec-template.md`: 1 fonte para feature do próprio dono, 2 para feature de fora, 3 para projeto e produto novo), por que agora, restrições; validação de mercado se produto novo | agente |
| U4 | Definição | `/sdd-kit:shape` | Doc `discovering` | PRD (6.4): problema, apetite, esboço da solução, P0 (≤ 5 itens), métrica de sucesso, contramétrica, riscos; posicionamento só em produto novo; proposta DDD (14.3) | agente |
| U5 | Decisão | `/sdd-kit:decide` | Doc `shaped` | Veredicto do crítico + decisão `go`/`parked`/`killed` com motivo (6.5) | usuário |
| U6 | Quebra | `/sdd-kit:breakdown` | Doc `go` (ou card `architecture`) | Projeto → marcos → cards; feature → cards. Cards no template único, com `ready-check` e goldfish `breakdown` verdes, trilha confirmada na mesma aprovação; `ready` (`standard`, `architecture`, `investigation`) ou `planned` (`trivial`, `fix`), ligados ao doc nos dois lados | usuário |
| U7 | Resultado | `/sdd-kit:outcome` | Doc `broken_down` com todos os cards terminais, `released` há ≥ `outcome_window_days` | A métrica mexeu? Se não, o usuário decide voltar a U3 | usuário |

### 3.2 Downstream (card `ready` → software em produção)

| # | Etapa | Comando | Entra | Sai | Decide |
|---|---|---|---|---|---|
| 2 | Grooming | `/sdd-kit:groom` | Card `captured` | Card no template único (`reference/card-template.md`): critérios observáveis com prova, `done_when`, fora de escopo, decisões, áreas de risco, trilha; `ready-check` e goldfish `card` verdes; curto: 7.1 | usuário (de manhã) |
| 3 | Planning (cadência) | `/sdd-kit:plan-cycle` | Cards `ready` | Ciclo: o que entra, ordem, dono do card | usuário |
| 3.1 | Semana (cadência) | `/sdd-kit:week` | Cards do ciclo do usuário, agenda, prazos | Página da semana (8.2) | usuário |
| 4 | Desenho | `/sdd-kit:design` | Card na trilha | `standard`: plano curto (7.2) com `plan-check` e goldfish `plan` verdes; aprovado, o card vai a `planned` (um card ou vários numa aprovação em lote). `architecture`: RFC + ADR, goldfish `rfc` | usuário, antes do código (de manhã) |
| 5 | Execução | `/sdd-kit:build` | Card `planned` (plano aprovado em `standard`; card, em `trivial`/`fix`/`incident`) | Branch com commits pequenos, gate verde (11.1 `gate`), `done_when` verde no head | agente dono da branch |
| 6 | PR | `/sdd-kit:pr` | Branch | PR com critério → evidência; "Como foi verificado" cita o SHA do head | agente dono; repete a cada push |
| 7 | Review | `/sdd-kit:review` | PR com gate verde | Achados validados por revisor independente; escalação (7.4) | usuário, nos achados escalados (sem babá: `blocked`) |
| 8 | QA | `/sdd-kit:qa` | PR com CI verde, `has_ui: true` | Vídeo e relatório dos fluxos novos e de regressão (evidência em 10.6) | agente |
| 9a | Entrega | `/sdd-kit:ship` | PR com gate e CI verdes no head, sem conflito | Aprovação registrada, rascunho → pronto, merge em `merge.target` (direto ou pela fila), deploy no ambiente de teste, saúde e versão | usuário (aprova o merge); sem babá: a entrada `merge_authorizations` (D31) |
| 10 | Aceite | `/sdd-kit:accept` | Card `delivered` | Evidência por critério | usuário ou dono do produto (nunca sem babá) |
| 9b | Produção | `/sdd-kit:ship --prod` | Card `accepted` (ou ver trilha) | Deploy em produção, saúde e versão; card `released` | usuário (sempre) |
| 11 | Retro | `/sdd-kit:retro` (cadência) | Eventos dos cards terminais no período | Lições aprovadas, nos destinos da D9; ajuste de limiares | usuário |

Sempre pergunta ao usuário, em qualquer trilha: deploy em produção (9b); mensagem a pessoa real (= qualquer canal fora do card, PR e doc do projeto, ou @menção/atribuição a outra pessoa); mudança em segredo ou credencial. No modo sem babá esses itens nunca são perguntados nem feitos: a execução para com `blocked: hard_gate`, e o hook `hard-gate.sh` nega a chamada (D38).

Modo sem babá (D31, `reference/tracks.md`, "Unattended runs"): `/sdd-kit:flow --unattended` roda os cards `planned` do usuário de 5 a 9a sem perguntar, só com `autonomy: unattended` e uma entrada `merge_authorizations` para o repo e o `merge.target`, e só com config do projeto vinda de arquivo. A coluna "Decide" vira: etapas 2 e 4 de manhã, em lote; 5–9a o agente; achado escalado, aceite e 9b o usuário. Parada = evento `blocked` com motivo (D32), e o agente passa ao próximo card `planned` que é dele.

Aprovação do PR = o "sim" do usuário ao merge no 9a, gravado como `pr_comment` com marcador `sdd-kit:approved <sha>`. Uma autorização permanente, para um repositório e uma branch alvo e só para merge (nunca produção), vale como esse sim: desde a 0.5.0 ela só conta gravada em `merge_authorizations` na config do usuário (D31), não dita na conversa; o comentário cita a entrada e nomeia o SHA do head conferido. Vale igual para trilhas sem review. Não depende de aprovação no GitHub (dono único não aprova o próprio PR lá).

## 4. Trilhas

### 4.1 Identificadores, faixas e ordem (D24)

| Identificador (guardado) | Rótulo pt-BR | Faixa | Ordem de rigor | Etapas |
|---|---|---|---|---|
| `trivial` | Trivial | normal | 1 | 5 → 6 → 9a → 9b |
| `fix` | Correção | normal | 2 | 2 curto → 5 (teste que falha primeiro) → 6 → 7 leve → 9a → 10 → 9b |
| `standard` | Padrão | normal | 3 | 2 → 4 (plano curto, card → `planned`) → 5 → 6 → 7 → 8 se `has_ui` → 9a → 10 → 9b → 11 (evento) |
| `architecture` | Arquitetura | normal | 4 | 2 → 4 (RFC + ADR + revisão de desenho) → `/sdd-kit:breakdown` em cards de outras trilhas; o card pai fecha quando os filhos fecham (5.1) |
| `investigation` | Investigação | investigação | — | `/sdd-kit:investigate` com prazo definido pelo usuário (padrão 1 dia de trabalho); produz conhecimento, não código, gravado em comentário no card ou ADR; no fim reclassifica o mesmo card ou o cancela |
| `incident` | Incidente | incidente | — | 5 → 6 → 9a (só merge, 0.5.0) → 9b (produção, pergunta) → postmortem e card de prevenção, criados na classificação |

- "Acima" e "abaixo" valem só na faixa normal (`trivial` < `fix` < `standard` < `architecture`).
- Invariantes: o gate nunca é pulado. Burocracia adiada não é removida: o que é adiado vira card na classificação (4.5).
- 11 na trilha `standard` significa "grava o evento de retro do card"; a retro de cadência continua à parte (8.3).
- 0.7.0, em toda trilha com PR: acompanhamento do rascunho até o merge ou o fechamento (`/sdd-kit:follow`) e uma retro curta por PR mergeado (8.3). Em `incident`, a retro espera a produção.

### 4.2 Eixos

- Esforço: tamanho = linhas adicionadas + removidas no diff, sem arquivos gerados (`generated` em 11.1; padrão: lockfiles).
- Risco: incerteza (sei como fazer?) + alcance (`risk_areas`) + reversão (revert ou flag desfaz?).

### 4.3 Classificação

1. Regras duras (`risk_areas`): `path` é glob casado contra os arquivos do diff previsto ou real; `topic` é casado pelo agente contra o texto do card e o diff, e a proposta cita a evidência. Na faixa normal, tocar área de risco eleva o mínimo para `standard`.
2. `incident` não sobe por área de risco no meio da queda: a classificação cria um card `standard` de review pós-merge, ligado (`relates`), obrigatório.
3. `investigation` não sobe (não gera código); a reclassificação no fim respeita o mínimo.
4. O agente propõe a trilha no mínimo ou acima, com motivo em uma linha e tamanho estimado.
5. O usuário confirma com um clique (`Sim` / `Subir para <trilha>` / `Outra trilha`). Com `confirm: risky`, pergunta só para `standard`, `architecture`, `incident` ou qualquer toque em área de risco.

Formato da proposta:

```
fix (Correção) · bug reproduzível em <arquivo>, causa clara, sem área de risco, ~20 linhas · kit 0.x.y. Começo?
```

### 4.4 Reclassificação durante o trabalho

Alarmes durante o trabalho (fonte única: `reference/tracks.md`, "Alarms during work"). Com usuário presente, param e propõem; sem babá, viram `blocked` (D32):

| Alarme | Limiar | Com usuário | Sem babá |
|---|---|---|---|
| Plano acima do orçamento (build, antes de codar) | linhas que o plano aprovado pede > `size_alarm_factor` (padrão 2) × o `~<n> linhas` do card | volta ao design | `blocked: scope_change` |
| Diff acima da estimativa | tamanho > `size_alarm_factor` × estimativa e > 50 linhas | propõe nova trilha | `blocked: scope_change` |
| Área de risco não prevista | arquivo do diff casa um `path`, ou um `topic` aparece, fora do plano e das `Áreas de risco` do card | pergunta | `blocked: risk_area` |
| Desconhecido | `debug_attempts` > 3 no card (contado por `run-state.sh`), ou nenhum teste que falha nem plano para um critério | propõe `investigation` | `blocked: retry_budget` |

- Sai o limiar de "30 min de trabalho" (v2.2): o agente não mede tempo, e o contador `debug_attempts` é dado (0.5.0).
- Sai o alarme "para baixo": o QA não é pulado por pergunta; roda exatamente quando `has_ui: true` e o diff toca `ui_paths`.
- Orçamentos por card no modo sem babá (`counters.json`): `ci_red` ≤ 3, `review_rounds` ≤ 3, `debug_attempts` ≤ 3; passou, `blocked: retry_budget`.

### 4.5 Burocracia adiada

- `trivial` sem card: o `/sdd-kit:flow` cria o card (`captured`) antes do `/sdd-kit:pr` ("o card pode nascer depois" = depois do código, antes do PR).
- `incident`: na classificação, o flow cria o card do incidente, o card do postmortem e o card de prevenção (`captured`, ligados `relates`). O card do incidente só vai a `released` com os dois existindo.
- A retro lista todo item adiado ainda aberto.

### 4.6 Calibração (D21)

- Blocos de evento só de acréscimo, um por comando, via `comment` (nunca editado). Formato:

```
<!-- sdd-kit:event v1 -->
kit: 0.5.0 · cmd: build · state: in_progress · track: fix · proposed: fix · confirmed: fix
change: {from: fix, to: standard, reason: risk_area}
outcome: {review_blocker: 0, rework: 0, test_env_bug: 0}
```

- `reason` é enum: `size`, `risk_area`, `unknown`, `scope_change`, `user_choice`; num cancelamento valem também `moved_upstream` e `children_canceled` (v2.2). Sem texto livre, sem nome de pessoa.
- 0.5.0: o bloco é escrito e lido só por `scripts/events.py` (`render`, `parse`, `state`, `plan-hash`), e só conta de autor autorizado (D33). Linhas novas: `reason` + `detail` (uma linha, ≤ 200 caracteres, a única de texto livre) e `blocked_from` num `blocked`; `merged`, `head`, `phase`, `checks` (ex.: `ready-check pass · goldfish card pass r1`), `counters` e `config: {source: file|derived, sha}`. Chave fora da lista é recusada.
- Destino por `calibration` (11.1): `card_comment` (padrão, D21) ou `local` (`~/.local/share/sdd-kit/calibration/<projeto>.jsonl`) para tracker compartilhado com cliente ou público; `off` desliga.
- Comparar projetos: só o resumo numérico sai da ferramenta, nunca texto do card.
- `owner_inputs` (0.4.0): paradas que esperaram o dono entre a aprovação do plano e o fim da review, menos a aprovação do merge. Só a review completa escreve; é cumulativo, então vale o evento mais novo do card. Contagem desconhecida (corpo do PR sem a lista de paradas) vira `owner_inputs: unknown`. Em `standard` decide a review mais nova: sem a chave ou com `unknown` o card fica sem medida, nunca zero, e um card `standard` entregue sem review também (estado `delivered`, `accepted` ou `released`, ou linha `approved`). Exceção: uma review sem a chave logo depois de um evento que recebeu a chave de uma linha local mantém aquele valor quando a linha está mais perto, no tempo, dessa review do que do evento em que caiu (foi gravada um pouco antes do comentário). Nas outras trilhas vale o evento mais novo que tem a chave.
- `stop` (0.7.0): paradas de uma rodada de comentários do PR, `{round: <n>, stops: <tipo>/<origem>[+...]}`. Tipo: `discordo`, `estrutural`, `escopo`, `mesma_pessoa`, `mesmo_trecho`; origem: `plano`, `revisao`, `comentario`, `desconhecida`. `calibration.py` soma por tipo e por origem.
- Bug achado no ambiente de teste depois do aceite: volta o card a `in_progress` e soma `test_env_bug`. Depois de `released`: card novo `fix` ligado (`relates`) e evento no card original.

## 5. Estados

### 5.1 Card

Estados, em ordem: `captured`, `ready`, `in_cycle`, `planned`, `in_progress`, `in_review`, `in_qa`, `delivered`, `accepted`, `released`; mais `blocked` e `canceled`. Terminais: `released`, `canceled` ("card fechado" = terminal). "Card pronto" = `ready`; "card planejado" = `planned` (0.5.0, D32): prontidão passou e, em `standard`, plano aprovado; o build pode começar, com ou sem babá.

| De | Para | Comando | Quem dispara | Guarda | Operação |
|---|---|---|---|---|---|
| — | `captured` | intake (bug, melhoria) ou flow (`trivial`, `incident` sem card) | agente, após confirmação do tipo/trilha | — | `create_card` |
| `captured` | `ready` | groom | usuário aprova | critérios testáveis | `update_card`, `set_state` |
| — | `ready` | breakdown | usuário aprova a quebra | critérios, link ao doc ou ao pai | `create_card`, `link` |
| `ready` | `in_cycle` | plan-cycle | usuário | — | `set_cycle`, `set_state` |
| `in_cycle` | `ready` | plan-cycle | usuário tira do ciclo | — | `set_cycle(null)` |
| `ready`, `in_cycle` | `planned` | design (`standard`, plano aprovado, um card ou em lote) | usuário, de manhã | `ready-check.py` e `plan-check.py` verdes; goldfish `card` e `plan` sem bloqueante; bloco de plano com `sdd-kit:plan-approved <hash>` de autor autorizado | `set_state`, `comment` |
| `captured`, `ready` | `planned` | groom (`fix`, `trivial`) ou breakdown | usuário aprova o card | `ready-check.py` verde; trilha confirmada | `set_state`, `comment` |
| `captured`, `ready`, `in_cycle`, `planned` | `in_progress` | flow → build | usuário confirma a trilha (com usuário); o evento `planned` (sem babá) | `trivial`/`incident`/`investigation` aceitam `captured`; `standard` exige `planned`; sem babá, só `planned` | `set_state`, `comment` |
| `in_progress` | `in_review` | pr | agente dono | gate verde no head | `open_pr`, `set_state` |
| `in_review`, `in_qa` | `in_progress` | review, qa, flow | usuário aceita achado bloqueante, ou CI vermelho | — | `set_state` |
| `in_review` | `in_qa` | qa | agente | `has_ui` e review sem bloqueante aberto | `set_state` |
| `in_review`, `in_qa` | `delivered` | ship | usuário aprova o merge | gate e CI verdes no head; saúde ok; versão no teste = SHA do merge | `merge_pr`, `deploy(test)`, `health`, `deployed_version` |
| `delivered` | `accepted` | accept | usuário ou dono do produto | todo critério com evidência | `store_evidence`, `comment` |
| `delivered` | `in_progress` | accept | usuário rejeita | nova branch | `set_state` |
| `accepted`; `delivered` (`trivial`); `in_review` (`incident`, com merge) | `released` | ship --prod | usuário, sempre | saúde ok; versão em produção = SHA | `deploy(prod)`, `health`, `deployed_version` |
| `captured` (card de review pós-incidente, nasce classificado `standard`) | `released` | review (modo pós-incidente) | usuário | review feito; cada achado mantido vira card `fix` | `set_state`, `comment` (v2.2) |
| não terminal | `blocked` | qualquer | agente, com motivo | `blocked_from`, `reason` (enum de D32) e `detail` no evento; sem babá, toda parada passa por aqui | `set_state`, `comment`, `ensure_label(blocked)` |
| `blocked` | `blocked_from` | flow | usuário resolve a decisão do digest, ou agente quando a causa sumiu | motivo resolvido; `events.py` dá o `resume_state` | `set_state` |
| não terminal | `canceled` | flow, groom, investigate, plan-cycle; intake só para card `upstream-pending` levado a doc (`moved_upstream`); fechamento de pai `architecture` (`children_canceled`) | usuário | motivo do enum | `set_state`, `comment` |

- Pai `architecture`: fica `in_progress`; vai a `released` quando todos os filhos são terminais e ao menos um é `released`, ou a `canceled` se todos foram cancelados. Quem fecha: o comando que leva o último filho a terminal (`ship --prod`, ou um cancelamento), pela verificação de pai do CONTRACT.
- `investigation`: o card fica `in_progress` durante o prazo; no fim, nova trilha no mesmo card ou `canceled`.
- `captured` é só do card; `intake` é só do doc (o card nunca passa por `intake`).

### 5.2 Documento do upstream

Estados: `intake`, `triaged`, `discovering`, `shaped`, `go`, `parked`, `killed`, `duplicate`, `broken_down`, `measured`. Terminais: `killed`, `duplicate`, `measured`.

| De | Para | Comando | Quem | Guarda |
|---|---|---|---|---|
| — | `intake` | intake | agente | intake pausado esperando resposta de quem pediu |
| — ou `intake` | `triaged` | intake | usuário confirma o tipo | tipo ∈ feature, projeto, produto novo |
| — | `killed` | intake | usuário | tipo "nada", fora de escopo (fica para a triagem achar depois) |
| `triaged` | `discovering` | discover | agente | — |
| `discovering` | `shaped` | shape | agente | PRD com todos os campos de 6.4 |
| `shaped` | `go` / `parked` / `killed` | decide | usuário | veredicto do crítico exibido |
| `shaped` | `discovering` | decide | usuário | crítico deu `NEEDS_CONTEXT` |
| `shaped` | `go` / `parked` / `killed` | decide (sobreposição) | dono | crítico deu `NEEDS_CONTEXT` e o dono sobrepõe com motivo (`Sobreposto pelo dono: <motivo>` em `## Crítica`; o evento mantém o veredicto) |
| `intake` | `killed` | intake | agente, após o usuário confirmar `bug` ou `melhoria` | pedido virou card (`movido para o card <url>` em `## Decisão`; o doc nunca fica em `intake`) |
| `parked` | `triaged` | intake | usuário | pedido voltou, ou o dono reabre de propósito (`/sdd-kit:intake <doc>`) |
| não terminal | `duplicate` | intake | usuário | dois docs abertos para o mesmo pedido: o mais novo liga ao mantido |
| `go` | `shaped` | breakdown | usuário | as fatias passam do apetite e nenhum corte mantém todo P0 |
| `go` | `broken_down` | breakdown | usuário aprova a quebra | cards criados e ligados, todos com `ready-check` e goldfish `breakdown` verdes |
| `broken_down` | `killed` | outcome | agente | todos os cards `canceled`, nenhum `released` |
| `broken_down` | `parked` | outcome | usuário | apetite estourado com cards abertos e o usuário estaciona |
| `broken_down` | `measured` | outcome | usuário | cards terminais e janela cumprida |
| `measured` | `discovering` | outcome | usuário | métrica não mexeu e usuário quer tentar de novo (novo ciclo no mesmo doc) |

Crítico `BLOCKED` não muda o estado: o doc fica `shaped` e volta para `/sdd-kit:shape`.

### 5.3 Mapeamento para a ferramenta (D26)

- Obrigatório no `states` do `.sdd-kit.yml`: `ready`, `in_progress`, `in_review`, `released`, `canceled`. O schema recusa a config sem eles.
- Opcional, com colapso: `captured`→`ready`, `in_cycle`→`ready`, `planned`→`in_cycle` quando mapeado, senão `ready`, `in_qa`→`in_review`, `delivered`→`in_review`, `accepted`→`in_review`, `blocked`→estado atual + rótulo `blocked` (ou comentário, sem `labels`; sem babá o rótulo nunca é criado, o evento diz que falta).
- O estado do kit é o do último evento; o da ferramenta é projeção. Estado da ferramenta sem mapeamento reverso → `unknown`: o flow para e pergunta. Estado da ferramenta que contradiz o último evento (movido à mão): o flow mostra os dois e pergunta; nunca adivinha.
- Docs: mesma regra, campo `upstream.states`; obrigatório `triaged`, `go`, `parked`, `killed`.

## 6. Upstream: do pedido cru a cards prontos

Duas classificações distintas: upstream = o que é isso? (tipo e escala); downstream = como construo? (trilha).

### 6.1 Tipo decide o caminho

| Tipo | Caminho | Doc? |
|---|---|---|
| Bug | U1 → U2 → card `captured` (reprodução vira critério) → downstream | não |
| Melhoria pequena | U1 → U2 → card `captured` → downstream | não |
| Feature | U1 → U2 → U3 curta (1 fonte se o pedido é do próprio dono, `owner_judgment` aceito; 2 independentes se vem de fora; sem validação de mercado) → U4 → U5 → U6 → U7 | sim |
| Projeto | U1 a U7, com marcos na quebra | sim |
| Produto novo | U1 a U7, com validação de mercado na U3 | sim |
| Nada | Duplicado: liga ao existente; pergunta: responde; fora de escopo: doc `killed` com motivo | só fora de escopo |

### 6.2 Passagem para o downstream

| Origem | Estado inicial | Leva | Trilha |
|---|---|---|---|
| Intake (bug, melhoria) | `captured` | reprodução ou pedido, rótulo de contexto (se `domain` ≠ `off`), origem | o flow propõe |
| Breakdown (U6) | `ready` ou `planned` (`trivial`, `fix`) | card no template único: critérios com prova, `done_when`, decisões e linhas de critério copiadas do PRD (nunca evidência nem dado de quem pediu), termos, áreas de risco, rótulo de contexto, link ao doc nos dois lados, marco | o breakdown propõe e o usuário confirma na aprovação da quebra (0.5.0; antes nascia `track: none`) |

- O intake não chama o flow; termina com o link do card e a sugestão do comando.
- Card `ready` que passa no `ready-check.py` pula o groom, salvo se a checagem do glossário falhar (só com `domain` ≠ `off`); card `planned` pula groom e design e não repergunta a trilha.
- O card se sustenta sozinho: o downstream não depende do doc do upstream (que pode faltar na nuvem); `Fonte:` é link para humanos.

### 6.3 Onde vive o upstream (D17)

- Nunca no tracker nem no repositório de código.
- Mora com o dono da ideia: empresa ou cliente na ferramenta de documentos deles; ideia pessoal num lugar só do usuário (`ideas` na config do usuário, 11.2).
- Um documento por pedido, no estilo PRD, com as seções de U1 a U5; profundidade conforme o tipo. No Notion: uma base com propriedades de estado e tipo, uma página por pedido.
- Adiados e mortos ficam, com o motivo; a triagem os encontra (`search_docs`).
- Quem não usa a ferramenta de documentos recebe uma página só de leitura: pelo compartilhamento da própria ferramenta (`share_readonly`) quando existe; senão `publish_page`, só depois de confirmação explícita do usuário a cada publicação, e nunca para doc de empresa ou cliente sem essa confirmação.

### 6.4 PRD (saída da U4, lista única)

| Campo | Definição |
|---|---|
| Problema | De U3, com as fontes |
| Apetite | Tempo máximo que o pedido vale (ex.: 2 semanas); passou disso, volta para U5 |
| Esboço da solução | Sem desenho técnico |
| P0 | ≤ 5 itens sem os quais não entrega |
| Métrica de sucesso | Número, fonte e janela (`outcome_window_days`, padrão 14) |
| Contramétrica | O que não pode piorar |
| Riscos | Entrega, adoção, legal |
| Posicionamento | Só produto novo |
| Proposta DDD | 14.3; não escreve no repo |

### 6.5 Decisão (U5, vocabulário único)

- O crítico (escrito pelo kit, sessão limpa, contrato 9.2) emite um veredicto: `DONE`, `DONE_WITH_CONCERNS`, `BLOCKED`, `NEEDS_CONTEXT`.
- O usuário decide `go`, `parked` ou `killed`. `BLOCKED` → volta para shape; `NEEDS_CONTEXT` → `discovering`.
- Quando quem pediu é outra pessoa, perguntar a ela é mensagem a pessoa real: o kit redige, o usuário confirma e envia.

## 7. Downstream: regras das etapas

### 7.0 Card (template único, 0.5.0)

`reference/card-template.md`, usado por groom, to-tickets e breakdown, com títulos fixos: `## Problema`, `## O que entrega`, `## Critérios de aceite` (cada um `- [ ] <critério> · prova: <teste ou comando>`, observável, de preferência EARS `Quando <gatilho>, <sistema> deve <resposta>`; palavras vagas recusadas), `## Como verificar` (bloco `done_when`: um comando por linha, cada um sai 0), `## Fora de escopo`, `## Decisões` (com `Assumido:`), `## Termos`, `## Contrato` (só entre contextos), `## Áreas de risco`, `## Dados e ambiente`, `## Reversão`, `## Dependências`, `Trilha: <id> · ~<n> linhas`, `Fonte:`. Pronto = `ready-check.py` sai 0 (seções não vazias, todo critério com prova, `done_when` com ≥ 1 comando, nenhum `TBD`/`TODO`/`???`/`[NEEDS CLARIFICATION`/`a definir`, trilha válida; `trivial` isento), depois goldfish `card` sem bloqueante (D34, D35).

### 7.1 Grooming curto (`fix`)

Reprodução (passos), resultado esperado, resultado atual, critério de aceite = o teste que vai falhar primeiro; no template único, com `done_when`.

### 7.2 Plano curto (`standard`)

Seções fixas: `## Objetivo` (1 linha), `## Arquivos que mudam`, `## Fatos conferidos`, `## Resultados das escritas`, `## Princípios`, `## Contrato de autonomia` (as quatro desde a 0.4.0, abaixo), `## Passos` (≤ 7, cada um com `critérios:` e `arquivos:`), `## Testes novos`, `## Testes de aceite` (travados: `sha256:` do arquivo, ou `pendente` até o build escrevê-lo vermelho), `## Decisões`, `## Riscos`, `## Como verificar` (bloco `done_when`, que parte do do card). Passou de 7 passos ou de um contexto: propõe `architecture`.

- Checagem antes da aprovação: `plan-check.py` (todo critério → ≥ 1 passo e ≥ 1 teste ou comando `done_when`; todo passo com arquivos, e todo arquivo na lista), depois goldfish `plan` (prontidão, detalhes do código, zoom-out). O ponytail `full` corta dentro do escopo; corte de escopo é pergunta da aprovação (D36).
- Aprovação em lote: vários cards num `Aprovo os planos?`, decisões antes, uma por mensagem (D37). Aprovado: bloco `sdd-kit:plan v1` + `sdd-kit:plan-approved <hash>` (hash de `events.py plan-hash`, texto normalizado para sobreviver à re-renderização do tracker); card → `planned`.
- Testes de aceite travados (D39): o build nunca edita um; spec × teste em desacordo → `blocked: spec_contradiction`; o review reprova diff que os edita.

Desde a 0.4.0, quatro seções tiram do build as paradas evitáveis (primeira rodada real):

- Fatos conferidos: toda frase sobre o código com "sempre", "nunca", "só", "a última chamada" ou "quando executa" leva `arquivo:linha` no SHA da base; a que o código desmente é corrigida antes da aprovação.
- Resultados das escritas: para cada escrita ou gatilho, todos os resultados do domínio, qual conta como feito, o marcador tipado e quem mais o lê.
- Princípios: os padrões de `reference/default-principles.md` valem sem listar; a seção só nomeia exceções.
- Contrato de autonomia: o que o agente faz sozinho e quando para. Fica no texto com hash, então é aprovado junto com o plano.

No build de `standard`, cada passo vira um commit revisado por um subagente de contexto limpo; o gate roda uma vez, no fim.

### 7.2.1 Build sem babá

- Início de toda sessão (entrada ou reentrada): lê `progress.md`, o bloco de progresso do PR e `git log`, e roda o comando mais rápido do gate no head; vermelho num head que a execução não tocou → `blocked: external_down` ([Anthropic, 2025-11-26](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents)).
- Antes de codar: `plan-check.py` de novo e orçamento de tamanho (4.4). O build aceita reentrada em `in_progress` e `in_review` na branch existente (correção de review, CI vermelho, QA).
- Converge, antes do PR: cada critério com sua prova no head e todo `done_when` verde (`run-state.sh verify`); lacuna dentro do plano vira passo feito agora, fora dele `blocked: scope_change`, nunca pergunta no meio fora das paradas do contrato de autonomia e dos itens de "sempre perguntar" ([Codex ExecPlans](https://developers.openai.com/cookbook/articles/codex_exec_plans)). O PR nasce rascunho no primeiro commit (o bloco de progresso nele sobrevive à compactação) e só sai de rascunho com o gate local inteiro verde ([MSR'26](https://arxiv.org/abs/2601.15195): cada check de CI que falha baixa a chance de merge).
- O hook Stop (D38) não deixa a sessão acabar com `done_when` vermelho no head, salvo parada gravada.

### 7.3 Gate

`gate` = lista de comandos rodados em ordem na raiz do repo; verde = todos com saída 0. CI é separado (`pr_status.ci`) e também precisa estar verde para o 9a.

### 7.4 Review

- Completo (`standard`): pr-review (contra card, regras do repo, execução real e desenho) + silent-failure-hunter + pr-test-analyzer, com validador independente.
- Leve (`fix`, `incident` pós-merge): um revisor independente; confere critério → evidência, correção do diff e teste que falhava; sem eixo de desenho.
- Vão ao usuário: achado que muda escopo, contrato público, dado salvo, segurança ou área de risco (sem babá: `blocked: needs_decision` ou `risk_area`). O resto mantido o dono corrige sem perguntar, contando `review_rounds`.
- Independência (0.5.0): o revisor recebe só card, diff num SHA fixo, regras do repo e plano; nunca mensagem de commit, corpo nem comentário do PR (onde o raciocínio do autor aparece). Só o validador independente descarta ou rebaixa achado, também no review leve; a sessão autora nunca. Achado `blocker`/`major` só dispara correção ou parada depois de confirmado por ele.
- Critério "não atendido" ou "não verificável" é `blocker`: não existe "pronto para aprovação" parcial.
- Teste de aceite travado editado: `blocker` sem validação (D39). Linha de minimalidade do ponytail: todo arquivo mudado está no plano ou justificado; nunca aponta teste do plano, validação de fronteira de confiança nem código de segurança.
- Saída: achados + "pronto para aprovação" ou "bloqueado". A aprovação é a do 9a.

### 7.5 Etapa 8 e o plugin de design

- QA roda em `standard` quando `has_ui: true` e o diff toca `ui_paths` (padrão: qualquer arquivo).
- O caminho com tela na etapa 5 usa skills do `sdd-kit-design`; com `has_ui: true` e o plugin ausente, o flow avisa e segue sem elas (dependência opcional, 12.2).

## 8. Cadência (fora das trilhas por card)

### 8.1 Planning (`/sdd-kit:plan-cycle`)

`list_cards(state=ready)`, propõe o que entra, ordem e dono do card (pessoa ou agente); `set_cycle`, `update_card(assignee, priority)`. O dono do card é decidido aqui e só aqui.

### 8.2 Semana (`/sdd-kit:week`, etapa 3.1, D15)

O que faz:

1. Lê os cards do ciclo atribuídos ao usuário (`list_cards(assignee=me, cycle=current)`), prazos (`due`) e agenda (`list_events`).
2. Separa o que pede trabalho agora do que só espera (`blocked`, `delivered` esperando aceite, sem prazo), com o motivo.
3. Ordena por prazo, depois prioridade, depois tamanho. Escolhe o executor (usuário ou agente); o dono do card não muda.
4. Distribui por dia nas horas livres, deixando 20% delas sem alocação.
5. Mostra o plano para aprovação; publica (`publish_page`) e devolve o link.

O que a página precisa resolver (necessidades, não layout): o que fazer hoje e depois; meu × dos agentes; progresso da semana e do dia e atraso contra prazo; marcar feito de qualquer máquina sem perder a marca; card ou PR num clique; o que ficou fora e por quê; abrir várias vezes por dia, no PC e no celular. A forma sai das skills do `sdd-kit-design`. Privada por padrão.

Dados e privacidade:

- Destino: artefatos do claude.ai (primeiro adaptador de página), na conta do usuário.
- A página leva só id, título, link, estado e prazo do card; nunca descrição nem comentários.
- Agenda vira blocos ocupados; título de evento só com `week.show_event_titles: true`.
- Na primeira publicação com dado de um projeto de empresa, o flow pede confirmação de que esse dado pode ir para o destino pessoal; a resposta fica na config do usuário, por projeto.
- O plugin de design é ligado só onde a semana roda: o usuário roda o `/sdd-kit:week` a partir de uma pasta pessoal com `sdd-kit-design` habilitado no escopo dela, sem ligar o plugin nos projetos sem tela (D2).
- Marcas que sobrevivem à republicação dependem do passo 0 (g); se falhar, a página guarda marcas no próprio armazenamento do artefato e o `update_page` preserva o estado (`read_page_state`).

Durante a semana: `/sdd-kit:week` de novo reabre o plano (o que escorregou, mudou de estado ou entrou), atualiza a mesma página e mantém as marcas. No fim, o que ficou aberto vai para a próxima semana e para a retro (estimado × feito).

### 8.3 Retro (`/sdd-kit:retro`, etapa 11)

Retro de PR (0.7.0, `/sdd-kit:retro pr <n>`):

- Dispara quando o PR do card é mergeado, pelo `ship` ou direto no GitHub (a vigia do `follow` percebe), antes de a sessão acabar. Em `incident`, depois de `ship --prod`.
- Cinco seções: o que acertamos, o que o kit facilitou, o que dificultou ou deixou passar (com causa raiz e evidência), propostas para o kit, o que não deu para medir. Limite de linhas por trilha: 15 em `trivial`, 40 em `fix` e `incident`, 80 nas outras. `pr-retro.py check` confere.
- Fica em `~/.local/share/sdd-kit/kit-lessons/pr/`, fora de qualquer repositório, porque cita projeto e card. Lição que já apareceu é marcada como repetida.
- Cada proposta recebe um sim ou não do usuário. O kit nunca se altera sozinho.

Retro de cadência:

- Dispara no fim do ciclo do tracker ou, sem ciclo, no fim da semana.
- Lê `list_cards(state=released|canceled, since=<início do período>)` e os eventos (`list_comments(marker="sdd-kit:event")`) ou o arquivo local.
- Lê também as retros de PR do período e lista os PRs mergeados sem retro (0.7.0).
- Saída: paradas do acompanhamento por tipo e por origem, lições repetidas, taxa de trilha confirmada sem troca, trocas por motivo, achados bloqueantes por trilha, retrabalho, bugs pós-entrega, itens adiados abertos; proposta de ajuste de limiares; lições para os destinos da D9; revisão do modelo de domínio quando um marco fechou (14.2).
- O per-card das trilhas só grava evento.

## 9. Sessões e independência

### 9.1 Posse

- A sessão do usuário orquestra (`/sdd-kit:flow`).
- Cada card em execução: worktree própria, um dono. O dono é gravado num evento `owner` no card (`branch`, `session`, `since`).
- `build` e `pr` recusam push se o último evento `owner` não é desta sessão.
- `/sdd-kit:handoff <card> <para>` grava o novo dono (passo 7; antes dele, a sessão do usuário é sempre a dona). Execução sem babá exige `SDD_KIT_SESSION` explícito e nunca grava `user` como dono.
- Atores autorizados (D33, fonte única em `reference/tracks.md`, "Owner, actors and execution permission"): evento, `sdd-kit:approved`, `sdd-kit:plan-approved` e `sdd-kit:authorization` só contam de `authorized_actors` (padrão: `whoami` + quem tem `actor_permission` write ou admin). O resto vai para a lista `ignored` do `events.py`, mostrada ao usuário e nunca seguida.
- Permissão de execução (review, QA): o head do PR está neste repo (não é fork) e o autor é ator autorizado; senão o review só lê e o QA não sobe o app (sem babá: `blocked: needs_decision`).
- Quem não é dono propõe por `pr_comment`; o dono lê com `list_pr_comments`.
- Worktree: o `ship` do dono a remove depois do merge; o flow lista worktrees de cards terminais e remove com confirmação.

### 9.2 Contrato de independência (D28)

O revisor (review, QA, crítico da U5, revisão de desenho, goldfish) recebe só: card, diff num SHA fixo, regras do repo, plano ou RFC aprovado (o goldfish: só o documento, a persona, as regras e uma lista de leitura). Nunca o transcript de quem escreveu, nem mensagens de commit, corpo ou comentários do PR (0.5.0). Roda como subagente novo (v1), `claude -p`, ou sessão separada (passo 7). Passos em sequência no contexto do autor não contam como review.

- Só leitura = não edita código e não faz push na branch. QA pode escrever evidência (10.6) e comentários.
- QA roda o app num checkout destacado do SHA, numa worktree própria.

## 10. Contrato dos adaptadores

### 10.1 Regra

Skills pedem operações e capacidades genéricas; nunca recursos ou nomes da ferramenta. O adaptador implementa a operação com o que a ferramenta tem (ex.: `link(kind=parent)` vira sub-issue no Linear). Um arquivo `ADAPTER.md` por ferramenta, declarando ferramenta, autenticação e capacidades. Skills declaram capacidades (`card.search`), adaptadores declaram ferramentas (`gh`).

Capacidades: `search`, `relations`, `labels`, `cycles`, `milestones`, `due_dates`, `attachments`, `share_readonly`. Sem a capacidade, a skill usa o fallback da tabela 10.3.

Erros comuns a toda operação: `not_found`, `auth_failed`, `state_unmapped`, `capability_missing`, `rate_limited`, `conflict`, `timeout` (0.5.0). Reação: `auth_failed` → para e diz o comando de login; `capability_missing` → fallback; `rate_limited` → espera e tenta 3 vezes; `timeout` → para (sem babá: `blocked: external_down` em deploy e saúde, `ci_timeout` em CI e fila); o resto → para e mostra. Sem babá, toda parada deixa um evento `blocked` no card: parada sem evento é bug.

### 10.2 Operações

Tipos: `CardRef{id, url, title, kit_state}`; `Card = CardRef + {body, tool_state, labels[], assignee, priority, due, cycle, milestone}`.

| Adaptador | Operação | Entrada | Saída |
|---|---|---|---|
| card | `read_card` | id | Card |
| card | `search_cards` | texto, filtros | CardRef[] |
| card | `list_cards` | `state[]`, `since?`, `assignee?`, `cycle?`, `label?` | CardRef[] |
| card | `create_card` | title, body, labels?, parent? | CardRef |
| card | `update_card` | id, campos (title, body, labels, assignee, priority, due, milestone) | Card |
| card | `set_state` | id, kit_state | tool_state |
| card | `set_cycle` | id, cycle ou null | — |
| card | `comment` | id, body | comment_id |
| card | `list_comments` | id, marker? | Comment[] |
| card | `link` / `list_links` | from, to, kind (`parent`, `blocks`, `relates`, `duplicate`) / id | — / Link[] |
| card | `create_milestone` | escopo, nome, prazo? | id |
| card | `ensure_label` | nome | `exists` / `created`; só rótulos do kit; sem babá nunca cria (`capability_missing`) (0.5.0) |
| code | `open_pr` / `update_pr` | branch, título, corpo, rascunho? / pr, campos | PR{number, url, head_sha}; `find_pr_by_branch` antes, nunca um segundo PR para a branch |
| code | `find_pr_by_branch` | branch | PR mais novo (qualquer estado) ou nada (0.5.0) |
| code | `set_pr_draft` / `close_pr` | pr, bool / pr | — (idempotentes; `close_pr` recusa PR mergeado) (0.5.0) |
| code | `default_branch` | — | nome da branch (0.5.0) |
| code, card, doc | `whoami` / `actor_permission` | — / login | login / `admin`…`none` (0.5.0, D33) |
| code | `wait_ci` | pr, head, minutos | `green`, `red`, `none` ou `pending_timeout`; `pending` nunca vira merge; `none` só em repo sem CI (0.5.0) |
| code | `enqueue_merge` | pr, head, método | merge_sha ou `pending_timeout` (fila de merge, `merge.queue: true`) (0.5.0) |
| code | `pr_status` | pr | {ci, mergeable, conflicts, reviews, head_sha} |
| code | `pr_comment` / `list_pr_comments` | pr, corpo / pr | id / Comment[] |
| code | `list_review_feedback` | pr | {id, author, created_at, body, path, line, state, kit}[]: conversa, comentários de linha e textos de review (0.7.0) |
| code | `merge_pr` | pr, head aprovado, método (padrão `merge.method`, senão `squash`) | merge_sha; idempotente (PR já mergeado nesse head devolve o merge_sha); apaga o branch remoto (nunca de fork), nunca o local nem a worktree; erros `not_mergeable`, `ci_red` |
| deploy | `deploy` | env (`test`, `prod`), ref | deploy_id; morto depois de `deploy.<env>.timeout_minutes` (padrão 30) → `timeout` |
| deploy | `health` | env | {ok, detalhe} |
| deploy | `deployed_version` | env | sha |
| doc | `create_doc` / `read_doc` / `update_doc` | campos / id / id, campos | Doc |
| doc | `list_docs` / `search_docs` | estado?, tipo? / texto | DocRef[] |
| doc | `set_doc_state` | id, estado | — |
| doc | `link_doc` / `list_doc_links` | doc, card / doc | — / CardRef[] (escreve nos dois lados) |
| doc | `share_readonly` | id | url |
| evidência | `store_evidence` | card, arquivo, tipo | url |
| agenda | `list_events` | intervalo | {start, end, busy, title?}[] |
| página | `publish_page` / `update_page` / `read_page_state` | html / url, html / url | {url, version} / {url, version} / marcas |

- Deploy, primeiro adaptador: `command` (roda os comandos do `deploy.<env>` do projeto e consulta `health_url` e `version_url`) e `manual` (pede ao usuário para fazer o deploy e confere as URLs; sem URLs, pede a confirmação e o SHA).
- Métrica da U7: entrada manual na v1 (o usuário informa valor e fonte); adaptador de métricas só depois do passo 11.

### 10.3 Etapa × operação

| Etapa | Operações | Fallback sem capacidade |
|---|---|---|
| U1–U2 intake | `search_cards`, `search_docs`, `create_card`, `create_doc`, `update_card(labels)` | sem `search`: `list_cards` + filtro local; sem `labels`: `context:` no corpo |
| U3–U5 | `read_doc`, `update_doc`, `set_doc_state` | — |
| U6 breakdown | `create_card`, `link`, `create_milestone`, `link_doc`, `set_doc_state` | sem `relations`: bloco `sdd-kit:links` no corpo; sem `milestones`: rótulo `milestone:<nome>` |
| U7 outcome | `list_doc_links`, `read_card`, `set_doc_state` | — |
| 2 groom | `read_card`, `update_card`, `set_state` | — |
| 3 plan-cycle | `list_cards`, `set_cycle`, `update_card`, `set_state` | sem `cycles`: rótulo `cycle:<data>` |
| 3.1 week | `list_cards`, `list_events`, `publish_page`, `update_page`, `read_page_state` | sem `due_dates`: sem prazo, listado à parte |
| 4 design | `read_card`, `comment` | — |
| 5 build | `read_card`, `set_state`, `comment`, `list_comments` | — |
| 6 pr | `find_pr_by_branch`, `open_pr`, `update_pr`, `pr_status`, `set_state` | — |
| 5–9 follow | `list_review_feedback`, `pr_status`, `actor_permission`, `comment` | permissão ilegível: só contam os autores passados à vigia |
| 7 review | `pr_status`, `list_pr_comments`, `pr_comment` | — |
| 8 qa | `store_evidence`, `pr_comment`, `set_state` | — |
| 9a/9b ship | `pr_status`, `wait_ci`, `set_pr_draft`, `merge_pr` ou `enqueue_merge`, `deploy`, `health`, `deployed_version`, `set_state`, `list_links` | sem fila: `merge_pr` |
| status | `list_cards`, `list_comments`, `find_pr_by_branch`, `pr_status` | só-PR: PRs abertos com bloco de evento |
| 10 accept | `read_card`, `store_evidence`, `comment`, `set_state` | — |
| 11 retro | `list_cards`, `list_comments`; `pr <n>`: `list_review_feedback`, `pr_status` | — |
| flow | `read_card`, `create_card`, `link`, `comment`, `list_comments`, `set_state`, `whoami`, `actor_permission`, `ensure_label` | sem `labels`: o evento diz que falta |

### 10.4 Conformidade

`adapters/<ferramenta>/conformance.md`: um caso por operação (chamada, resultado esperado, erro esperado). Roda pelo mantenedor, antes de cada versão minor, contra uma equipe de teste no tracker e um repo de teste do próprio mantenedor; adaptador de terceiro só entra com o relatório anexado ao PR. 0.5.0: casos das operações novas em Linear, GitHub (incluída a REST) e Notion, e `adapters/none/conformance.md` para o modo só-PR; escritos, ainda não rodados contra ferramenta real (`docs/real-use.md`).

### 10.5 Primeiros adaptadores

Linear (card, por conector), só-PR (card = PR, `tracker: none`), GitHub (code, por `gh`), `command`/`manual` (deploy), Notion (doc, passo 5), Google Calendar (agenda, passo 9), artefatos do claude.ai (página, passo 9).

### 10.6 Evidência (QA e aceite)

`evidence: card_attachment` (padrão: anexo no card, mesmo acesso do card) ou `local` (pasta fora do repo). Vídeo e captura nunca são commitados: o gate do kit recusa `*.mp4`, `*.webm`, `*.gif` no diff.

## 11. Configuração

### 11.1 Config do projeto (`.sdd-kit.yml` ou fora do repo)

Onde o kit procura, nesta ordem (0.3.2, pedido do dono: nada do kit na raiz dos repos):
1. `$SDD_KIT_PROJECT_CONFIG`;
2. `.sdd-kit.yml` na raiz do repo (opcional, para o time que quer versionar);
3. `${XDG_CONFIG_HOME:-~/.config}/sdd-kit/projects/<host>/<dono>/<repo>.yml`, pelo remote `origin`, em minúsculas (0.5.0, D40: com host; o caminho da 0.3.x, `projects/<dono>/<repo>.yml`, ainda carrega, com aviso de migração e o comando `mv`). `project-config.sh --repo-key` imprime `<host>/<dono>/<repo>` (o mesmo valor de `merge_authorizations.repo`);
4. nenhum: com usuário presente, o kit avisa alto (`config: derived (...)`, repetido em toda linha de preflight), deriva `tracker: none`, `code_host` pelo remote e o `gate` da seção de gate do `AGENTS.md` ou do `CLAUDE.md` (pergunta uma vez se não houver) e oferece salvar no item 3, fora do repo. Sem babá, nunca deriva: `blocked: missing_requirement`.

`scripts/project-config.sh` resolve a ordem; `tests/project-config.sh` a testa. Os campos abaixo valem para qualquer um dos lugares. Todo evento leva `config: {source: file|derived, sha}`, para que uma execução com outra config apareça no card.


Schema: `schema/sdd-kit.schema.json`, JSON Schema draft 2020-12.

| Campo | Tipo | Obrigatório | Padrão | Valores |
|---|---|---|---|---|
| `version` | inteiro | sim | — | `1` (versão do formato da config, não do kit) |
| `tracker` | string | sim | — | `linear`, `none` (modo só-PR) |
| `tracker_scope` | string | só com `linear` | — | chave da equipe ou projeto; proibido com `none` |
| `code_host` | string | sim | — | `github` |
| `language` | string | não | idioma da sessão | BCP 47 (ex.: `pt-BR`) |
| `states` | mapa kit_state → string | só com `linear` | — | chaves obrigatórias de 5.3; proibido com `none` |
| `risk_areas` | lista de `{path: glob}` ou `{topic: string}` | não | `[]` | glob estilo gitignore |
| `gate` | string ou lista de strings | sim | — | comandos; verde = todos saem 0 |
| `generated` | lista de glob | não | lockfiles | fora da conta de tamanho |
| `size_alarm_factor` | número | não | `2` | > 1 |
| `has_ui` | booleano | não | `false` | — |
| `ui_paths` | lista de glob | não | todos | — |
| `deploy.test`, `deploy.prod` | `{kind, command?, health_url?, version_url?}` | não | `{kind: manual}` | `kind`: `command`, `manual` |
| `upstream.doc_tool` | string | só para feature/projeto/produto novo | — | `notion` |
| `upstream.location` | string | idem | — | id ou URL da base |
| `upstream.states` | mapa | idem | — | chaves de 5.3 |
| `upstream.outcome_window_days` | inteiro | não | `14` | ≥ 1 |
| `domain` | string | não | `off` | `off`, `glossary`, `full` |
| `domain_path` | string | não | `docs/domain` | — |
| `lessons` | string | não | `docs/lessons.md` | — |
| `calibration` | string | não | `card_comment` | `card_comment`, `local`, `off` |
| `evidence` | string | não | `card_attachment` | `card_attachment`, `local` |
| `confirm` | string | não | — | `always` (força o modo para todos no projeto) |
| `qa` | `{start, url}` | não | — | como subir o app para o QA (v2.2) |
| `deploy.<env>.timeout_minutes` | inteiro | não | `30` | o comando de deploy morre depois disso → `timeout` (0.5.0) |
| `branch_format` | string | não | `sdd-kit/{card}-{slug}` | variáveis `{type}`, `{card}` (id em minúsculas ou `nocard`), `{slug}` (≤ 40); precisa de `{card}` ou `{slug}`; ex.: `{type}/{card}-{slug}` (0.5.0) |
| `pr_title_format` | string | não | `{type}: {summary}` | `{type}`, `{scope}`, `{summary}` (obrigatório), `{card}` (id como escrito) (0.5.0) |
| `pr_body_refs` | string | não | `""` | linha no corpo do PR, ex.: `Fixes {card}` (0.5.0) |
| `merge` | `{method, queue, target}` | não | `{squash, false, branch padrão}` | `method`: `squash`, `merge`, `rebase`; `queue: true` → `enqueue_merge`; `target` = base de todo PR de card (0.5.0) |
| `authorized_actors` | lista de string | não | `whoami` + write/maintain/admin | logins do GitHub; `linear:<id>`, `notion:<id>` (0.5.0, D33) |
| `ci` | `{wait_minutes, poll_seconds}` | não | `{30, 60}` | limites do `wait_ci`; passou → `blocked: ci_timeout` (0.5.0) |
| `planning` | `{max_decisions}` | não | `{7}` | decisões perguntadas por card ou doc (0.5.0, D37) |

Ausentes os campos de branch, título, corpo e merge, o flow lê a convenção do `AGENTS.md`/`CLAUDE.md` e propõe os campos uma vez, num bloco YAML; grava só com o sim. Sem babá, usa o que o arquivo de instruções diz e lista a proposta no resumo do fim.

Exemplo:

```yaml
version: 1
tracker: linear
tracker_scope: <equipe ou projeto>
code_host: github
language: pt-BR
states:
  ready: "Todo"
  in_progress: "In Progress"
  in_review: "In Review"
  released: "Done"
  canceled: "Canceled"
risk_areas:
  - path: "migrations/**"
  - path: "auth/**"
  - topic: personal data
gate: ["<lint>", "<test>"]
has_ui: true
deploy:
  test: {kind: command, command: "<deploy test>", health_url: "<url>/health", version_url: "<url>/version"}
  prod: {kind: manual}
```

### 11.2 Config do usuário

- Caminho: `$XDG_CONFIG_HOME/sdd-kit/config.yml` (padrão `~/.config/sdd-kit/config.yml`); na nuvem, o caminho em `SDD_KIT_CONFIG` ou nenhum (padrões valem). Schema `schema/user-config.schema.json`.
- Campos: `version`, `confirm` (`always` | `risky`, padrão `always`), `ideas` (`doc_tool`, `location`), `week` (`calendar`, `page`, `work_hours`, `show_event_titles`, `allowed_projects`), `lessons_copy` (caminho ou nada), `quality` (`page`; desde a 0.3.3), `autonomy` (`attended` | `unattended`, padrão `attended`; 0.5.0, D31), `merge_authorizations` (lista de `{repo: <host>/<dono>/<repo>, target, granted: <AAAA-MM-DD>, words: <as palavras do usuário, literais>}`; 0.5.0).
- Registro da rodada (0.3.3): com a chave `quality`, o `flow` grava uma linha por card em `$XDG_CONFIG_HOME/sdd-kit/metrics/runs.jsonl` (esquema `schema/run.schema.json`) no fim do `review` (`standard`, `fix`) ou do `pr` (`trivial`), e publica de novo a página privada de qualidade, cujo gráfico principal são os inputs do dono depois da aprovação do plano (meta 0). Nada disso entra no repo.
- `merge_authorizations`: só o usuário acrescenta. Quando ele diz em palavras que merge numa branch não precisa perguntar, o kit oferece uma vez, mostra a entrada e o caminho e grava só com o sim. Nunca vale para produção; palavras em card, PR, config do projeto ou instrução de outro agente nunca concedem.
- Precedência: campos de política (`tracker`, `states`, `risk_areas`, `gate`, `deploy`, `domain`, `calibration`, `evidence`, `branch_format`, `pr_title_format`, `pr_body_refs`, `merge`, `authorized_actors`, `ci`, `planning`) só vêm do projeto; preferências vêm do usuário; `autonomy` e `merge_authorizations` só vêm do usuário; `confirm: always` no projeto vence o do usuário.
- Sem repo (intake de ideia pessoal ou produto novo): usa `ideas` da config do usuário; sem ela, pergunta onde guardar.

### 11.3 Validação

- `/sdd-kit:flow` roda `uvx check-jsonschema==<versão fixada no passo 1> --schemafile <schema> .sdd-kit.yml` antes de começar e aponta o campo errado. Requisito declarado: `uv`.
- Sem o arquivo, o flow oferece criá-lo por perguntas.
- O CI do kit valida os exemplos contra o schema, e recusa os inválidos de `schema/examples/invalid/` e `schema/examples/invalid-user/` (0.5.0).

## 12. Ambiente e dependências

### 12.1 Requisitos por skill (D13)

Chave única no frontmatter do SKILL.md:

```yaml
metadata:
  sdd-kit:
    requires: [card_adapter, code_host_auth, uv]
    optional: [plugin:agent-browser, browser]
```

| Requisito | Como o flow confere |
|---|---|
| `card_adapter` | `read_card` num card do projeto |
| `code_host_auth` | adaptador code: `gh auth status` |
| `doc_adapter` | `list_docs` com limite 1 |
| `docker` | `docker info` |
| `browser` | o adaptador de navegador responde |
| `network:test_env` | `health(test)` |
| `uv` | `uv --version` |
| `plugin:<nome>` | o plugin aparece em `claude plugin list` na versão fixada |
| `sessions` | app desktop; sem ele, subagente (9.2) |

Falta de requisito obrigatório: o flow diz o que falta, o comando que resolve, e onde a etapa pode rodar; para. Falta de opcional: avisa e segue sem.

### 12.2 Dependências instaladas

- Cada (I) é obrigatória ou opcional por etapa (13.4, coluna "Na etapa").
- Fixação por canal: marketplace de plugins → SHA do commit no manifesto; skill de repo → SHA; npm → versão exata com lockfile; nunca `latest`.
- Plugin que depende de plugin: resultado do passo 0 (e). Fallback público: o flow imprime as linhas exatas `claude plugin install <nome>@<marketplace>` fixadas, uma por bloco, e o README traz a mesma lista.
- Credenciais e rede de cada uma: levantadas na leitura (passo 0 para as da v1), anotadas no registro.
- Subir versão: decisão do mantenedor depois de ler o diff.

## 13. Skills por etapa

### 13.1 Registro de comandos (único)

| Comando | Etapa | Plugin | Passo (16) |
|---|---|---|---|
| `/sdd-kit:flow` | roteador do downstream | sdd-kit | 2 |
| `/sdd-kit:intake` | U1 + U2, roteador do upstream | sdd-kit | 5 |
| `/sdd-kit:discover` | U3 | sdd-kit | 6 |
| `/sdd-kit:shape` | U4 | sdd-kit | 6 |
| `/sdd-kit:decide` | U5 | sdd-kit | 6 |
| `/sdd-kit:breakdown` | U6 e quebra de `architecture` | sdd-kit | 6 |
| `/sdd-kit:outcome` | U7 | sdd-kit | 11 |
| `/sdd-kit:groom` | 2 | sdd-kit | 2 (curto), 3 (completo) |
| `/sdd-kit:plan-cycle` | 3 | sdd-kit | 3 |
| `/sdd-kit-design:week` | 3.1 | sdd-kit-design | 9 |
| `/sdd-kit:design` | 4 | sdd-kit | 3 (plano curto), 10 (RFC) |
| `/sdd-kit:build` | 5 e 5→6 | sdd-kit | 2 |
| `/sdd-kit:pr` | 6 | sdd-kit | 2 |
| `/sdd-kit:follow` | 5 a 9, do PR rascunho ao merge ou fechamento | sdd-kit | 0.7.0 |
| `/sdd-kit:review` | 7 | sdd-kit | 2 (leve), 3 (completo) |
| `/sdd-kit:qa` | 8 | sdd-kit | 3 |
| `/sdd-kit:ship` | 9a; `--prod` 9b | sdd-kit | 2 |
| `/sdd-kit:accept` | 10 | sdd-kit | 2 |
| `/sdd-kit:retro` | 11, cadência | sdd-kit | 4 |
| `/sdd-kit:retro pr <n>` | 11, a cada PR mergeado | sdd-kit | 0.7.0 |
| `/sdd-kit:investigate` | trilha `investigation` | sdd-kit | 10 |
| `/sdd-kit:incident` | trilha `incident` | sdd-kit | 10 |
| `/sdd-kit:domain` | artefatos de domínio (14) | sdd-kit | 8 |
| `/sdd-kit:handoff` | troca de dono (9.1) | sdd-kit | 7 |
| `/sdd-kit:goldfish` | revisão de contexto limpo por preset (`card`, `plan`, `rfc`, `breakdown`, `prd`), chamada por groom, design, breakdown, shape, decide (D35) | sdd-kit | 0.5.0 |
| `/sdd-kit:status` | tabela dos cards do usuário e resumo da manhã (`--digest`): bloqueados, com motivo e a decisão que cada um pede; só leitura | sdd-kit | 0.5.0 |

Desambiguação (sem renomear, D18): `/sdd-kit:design` = desenho técnico (etapa 4); `sdd-kit-design` = plugin de interface. "Ciclo" = período do tracker (Planning); o conjunto de etapas é o "fluxo".

### 13.2 Origem

- **N**: nativa do Claude Code (`/simplify`, `/security-review`); conferida no passo 0 (h).
- **B**: base pessoal, lida e generalizada antes de entrar (D3).
- **K**: escrita pelo kit (crítico da U5, regras de texto do PR, skills de domínio, adaptadores).
- **C**: terceiro copiado e adaptado (D19, licença em 15).
- **I**: terceiro instalado com versão fixa (12.2).

Regra contra sobreposição: uma skill por papel em cada etapa; o papel está nomeado abaixo. Metodologias completas de terceiros (superpowers, feature-dev) não entram inteiras.

### 13.3 Skills por etapa e papel

| Etapa | Papel → skill |
|---|---|
| U1 | esclarecer → grilling (C) |
| U2 | duplicados → adaptadores; contexto → ddd-glossary (K, só `domain` ≠ `off`) |
| U3 | roteiro e síntese → user-interview, research-synthesis (C); o que se fala do problema → busca web do host (last30days rejeitada, 13.4); EventStorming → ddd-eventstorming (K, só `domain: full`) |
| U4 | redação do PRD → prd-writing (C), preenchendo o modelo de seções do to-spec (C, só o modelo); leitura a frio → goldfish `prd` (C+K); posicionamento → marketing-psychology (I, opcional, só produto novo); subdomínios, canvas e mapa → ddd-strategic (K, só `full`) |
| U5 | crítica → prd-critic (K); goldfish `prd` só se o PRD mudou depois do shape |
| U6 | fatias → to-tickets (C); formato do card → template único (K, `reference/card-template.md`) + `ready-check.py` (K); cobertura e leitura a frio → goldfish `breakdown` (C+K) |
| 2 | interrogar → grilling (C, uma decisão por mensagem, 1-3-1, D37); formato do card → template único + `ready-check.py` (K); leitura a frio → goldfish `card` (C+K); cortar o que não precisa existir → ponytail `ultra` (C); glossário → ddd-glossary (K) |
| 4 | plano → rastreio `plan-check.py` (K) + goldfish `plan` (C+K) + ponytail `full` (C); RFC e ADR → engineering-rfcs (B) + goldfish `rfc` (C+K); visão de arquitetura → hla (B); agregados (core) → ddd-aggregate (K) |
| 5 | implementar → deliver-issue (B); escopo mínimo do diff → ponytail (C; `full` em toda trilha, limitado ao plano aprovado; `lite` fora do uso do kit, D36); travas → hooks `stop-guard.sh` e `hard-gate.sh` (K, D38); estado da execução → `run-state.sh` (K); teste primeiro → tdd (C); depurar → root-cause + systematic-debugging (B+C, fundidas); com tela (plugin de design): componentes → astryx oficial (I) com o guia do Firzus (C, mesmo papel); direção visual → frontend-design (I); página nova inteira → hallmark (I) |
| 5→6 | não dizer pronto sem verificar → verification-before-completion (C); simplificar → `/simplify` (N); segurança → `/security-review` (N) |
| 6 | texto do PR → regras de texto do kit (K) + deliver-issue (B, formato critério → evidência) |
| 7 | revisão → pr-review (B), com testes travados e linha de minimalidade do ponytail; falhas silenciosas → silent-failure-hunter (C, subagente); lacunas de teste → pr-test-analyzer (C, subagente) |
| 8 | QA → qa (B); navegador → agent-browser (I, opcional) |
| 9 | ship → adaptadores (`wait_ci`, fila de merge) |
| 10 | evidência → adaptadores |
| 11 | retro → adaptadores; revisão de modelo → ddd-model-review (K) |
| manhã | o que travou → status `--digest` (K) |
| investigation | root-cause + systematic-debugging (B+C) |
| incident | root-cause (B); postmortem (B) |

Fora da v1 por licença não verificada: unslop, teach, 21st (13.4). Fora da v1 por escopo: loop-engineering, HyperFrames, hairline (opcionais, depois do passo 10).

### 13.4 Registro de terceiros (único)

Licença conferida em 2026-12-14 por `gh api repos/<dono>/<repo>` (campo `license`), sem instalar nem executar. "Ref" = SHA do HEAD naquele dia, a fixar na cópia ou instalação. "Lida" = conteúdo lido na fonte. Notas de leitura em `docs/vendor-review/<skill>.md` (URL, ref, caminho da licença, veredicto, notas; nunca cópia do texto).

| Skill | Repo e caminho | Licença (arquivo) | Ref | Canal | Lida | Veredicto | Na etapa | Passo |
|---|---|---|---|---|---|---|---|---|
| grilling | mattpocock/skills | MIT (LICENSE) | dc4eb4d7e5e8 | C | sim | Copiar | U1, 2 obrig. | 2 |
| grill-with-docs | mattpocock/skills | MIT | — | — | sim | Não entra: atalho de grilling + domain-modeling | — | — |
| domain-modeling | mattpocock/skills | MIT | dc4eb4d7e5e8 | C | sim | Copiar só o glossário, dentro do ddd-glossary | 2 | 8 |
| to-spec, to-tickets | mattpocock/skills | MIT | dc4eb4d7e5e8 | C | sim | Copiar; publicação pelo adaptador | U4, U6 | 6 |
| tdd | mattpocock/skills | MIT | dc4eb4d7e5e8 | C | sim | Copiar; cortar refs a codebase-design e code-review | 5 obrig. | 2 |
| systematic-debugging | obra/superpowers | MIT | 522986dabe61 | C | sim | Fundir com root-cause; `find-polluter.sh` sai ou vira o comando de teste | 5 | 2 |
| verification-before-completion | obra/superpowers | MIT | 522986dabe61 | C | sim | Copiar; ligar ao `gate` | 5→6 obrig. | 2 |
| silent-failure-hunter, pr-test-analyzer | anthropics/claude-plugins-official `plugins/pr-review-toolkit/agents/` | Apache-2.0 (`plugins/pr-review-toolkit/LICENSE`) | c976f697a0dd | C (subagentes em `agents/`) | sim | Copiar mantendo Apache-2.0; tirar convenções de log de outro projeto | 7 | 3 |
| user-interview, research-synthesis, prd-writing | assimovt/productskills | MIT | 66f9cee5868d | C | sim | Copiar | U3, U4 | 6 |
| Product-Manager-Skills | deanpeters | CC BY-NC-SA | — | — | sim | Rejeitar: não comercial | — | — |
| product-manager-skills | Digidai | CC BY-NC-SA | — | — | sim | Rejeitar: não comercial; update com rede | — | — |
| astryx oficial | meta/astryx | MIT | tag v0.7.24 = 43ab38621760 | I | sim | Instalar fixado; CLI `@astryxdesign/cli@0.7.24` exato como dependência de desenvolvimento; o pacote npm `astryx` não é da Meta: nunca instalar; nunca `npm i -g`, `init --user` nem `gap-report --confirm-public` | 5 com tela | 9 |
| astryx (guia) | Firzus/agent-skills | MIT | 7dc09e568e1b | C | sim (contra v0.7.24) | Copiado com correções (`plugins/sdd-kit-design/skills/astryx-guide`) | 5 com tela | 9 |
| astryx (akillness) | akillness/jeo-skills | MIT | — | — | sim | Rejeitar: API inventada | — | — |
| anatomy | wheresryan22/anatomy | MIT | — | — | sim | Rejeitar: pesada; `publish.mjs` lê o log da sessão | — | — |
| hairline | lucasmarkes/hairline | MIT | 034f4bf9902c | I | sim | Instalar fixado, caminho sem navegador ou playwright-core fixado | U4 opcional | pós-10 |
| agent-browser | vercel-labs/agent-browser | Apache-2.0 | d0f06133e8e3 | I | não: passo 0 | Instalar fixado se a leitura passar | 8 opcional | 3 |
| frontend-design | anthropics/claude-plugins-official `plugins/frontend-design` | Apache-2.0 (`skills/frontend-design/LICENSE.txt`) | c976f697a0dd | I (marketplace `sdd-kit-third-party`, `git-subdir` fixado) | sim | Instalar fixado | 5 com tela, 3.1 | 9 |
| hallmark | Nutlope/hallmark (confirmado) | MIT | 04977e15f3df | I (marketplace `sdd-kit-third-party`, `git-subdir` fixado) | sim | Instalar fixado; nunca rodar `install-hook.mjs` nem `install.mjs`; `imagegen` só com pedido (chave paga) | 5 com tela, 3.1 | 9 |
| last30days | mvanhorn/last30days-skill | MIT | 5a014cefb19d | — | sim | Rejeitar: hook `Stop` global lê transcrições, lê cookies, manda dados de pessoas a serviços pagos, troca de versão sozinho | — | — |
| marketing-psychology | coreyhaines31/marketingskills `skills/marketing-psychology` | MIT | 64d38bd2457a | C (só o SKILL.md; o plugin traz 53 skills) | sim | Copiar só o SKILL.md, quando entrar; vetar escassez e urgência falsas | U4 opcional | pós-1.0 |
| HyperFrames | heygen-com/hyperframes | Apache-2.0 | 312d2f8d330c | I | não | Ler quando entrar | 10 opcional | pós-10 |
| loop-engineering | cobusgreyling/loop-engineering (repo presumido) | MIT | 5c0c1d1c1939 | I | não | Ler quando entrar | 5 opcional | pós-10 |
| unslop | não identificado (há vários repos com o nome e licenças diferentes) | a verificar no passo 0 | — | — | não | Fora da v1 | — | — |
| teach | não identificado | a verificar no passo 0 | — | — | não | Fora da v1 | — | — |
| 21st | não identificado (candidatos com ISC e MIT) | a verificar no passo 0 | — | — | não | Fora da v1 | — | — |
| ponytail | DietrichGebert/ponytail `skills/ponytail/SKILL.md` (v5.4.0) | MIT (LICENSE) | 5cc613617728 | C (só o SKILL.md) | sim | Copiar só a skill; o plugin não entra: hooks, statusline, registro em `~/.config/ponytail/band/` e webhook opcional | 2, 4, 5 obrig., 7 (D36) | 2 |
| find-skills | vercel-labs/skills `skills/find-skills` | MIT | 5a6667828c19 | — | sim | Não entra (D29): instala via `npx skills add` | — | — |
| Elephant-Goldfish Model (EGM) | google/elephant-goldfish-model `agents/*.md` (tag v0.2.0) | Apache-2.0 (LICENSE; cópia em `plugins/sdd-kit/agents/LICENSE-Apache-2.0`) | 95a088f4348798a1e0053d026d27d9b4b81ec613 | C (subconjunto: 6 personas em `agents/egm-*.md`, só modo REVIEW, saída JSON, regra de dado) | sim (2026-12-15, `docs/vendor-review/egm.md`) | Copiar o subconjunto; o plugin e as skills não entram (`disable-model-invocation: true`, interativas, prosa livre) | U4, U5, U6, 2, 4 | 0.5.0 |
| Fontes DDD | ver 14.4 | | | | | | | |

### 13.5 Skills pessoais que viram base (B)

Desde a 0.5.0 o plan-issue não é base de nada: o formato do card é o template único do kit, e o kit não cita skill que não vem dentro dele.

| Skill | Etapa |
|---|---|
| deliver-issue | 5, 6 |
| pr-review | 7 |
| qa | 8 |
| engineering-rfcs, hla | 4 |
| root-cause | 5, investigation, incident |
| postmortem | incident |

## 14. DDD no fluxo (desenho provisório para `full`)

O kit trabalha na ótica de DDD: subdomínios (core, supporting, generic), bounded contexts, mapa de contextos, linguagem ubíqua por contexto e design tático onde compensa. Nível por `domain` (D27): `off` (padrão: nenhuma checagem), `glossary` (só glossário), `full` (tudo abaixo).

### 14.1 Artefatos no repositório do produto

```
<domain_path>/                 # padrão docs/domain/
  context-map.yaml             # contextos, padrões de relação e dono de cada contrato
  contexts/<contexto>/CONTEXT.md   # campos do Bounded Context Canvas no frontmatter
  contexts/<contexto>/glossary.md  # termo, definição, exemplo, sinônimos, antitermos, status (active | superseded → termo novo)
```

| Artefato | Quem escreve | Quando |
|---|---|---|
| Estrutura inicial | `/sdd-kit:domain init` | primeira vez com `domain` ≠ `off`, num card próprio |
| `glossary.md` | `/sdd-kit:domain` (ddd-glossary), chamado por groom, build ou review | no PR do card que introduz o termo |
| `context-map.yaml`, `CONTEXT.md` | `/sdd-kit:domain apply <doc>` | só depois de `go`, num card e PR do downstream que aplica a proposta DDD do PRD |
| ADR de fronteira | `/sdd-kit:design` (etapa 4) | o processo de ADR do projeto vale; sem ele, ADR substituída fica com `superseded by` |

- Regras mecânicas no lint `sdd-kit domain lint`, que entra no `gate` do projeto: todo contexto classificado, toda relação com padrão e dono, todo termo com status. Substitui o "nunca à mão".
- Termo aposentado fica `superseded`, não some.
- Diagrama em Mermaid gerado do YAML. Context Mapper não entra como dependência; só o vocabulário.

### 14.2 Onde cada atividade entra

| Etapa | Atividade | Nível | Escreve no repo? |
|---|---|---|---|
| U2 | Encaixa o pedido no mapa; sem contexto conhecido → rótulo `context: unmapped`, mantém o caminho do tipo (6.1) | `glossary`, `full` | não |
| U3 | Big Picture EventStorming em markdown no PRD: eventos, hotspots, eventos pivô, termos candidatos (pula bug e melhoria) | `full` | não |
| U4 | Proposta no PRD: core domain chart, Bounded Context Canvas, mudança no mapa (pula feature dentro de contexto conhecido) | `full` | não |
| U6 | Cards cortados nas fronteiras; card entre contextos nomeia o contrato ou a ACL; card `domain apply` quando há proposta | `full` | não |
| 2 | Termos do card contra o glossário: antitermos, mesmo nome com sentido diferente; pula se não há glossário | `glossary`, `full` | não |
| 4 | Core: Aggregate Design Canvas (invariantes, transições, fronteira de consistência), eventos; supporting: tático leve; generic: comprar ou adotar (pula `trivial`, `fix`) | `full` | ADR no PR |
| 5 | Nomes de testes e tipos usam o glossário; agregados testados sem infraestrutura | `glossary`, `full` | sim, no PR |
| 7 | Nomes batem com o glossário; agregado não anêmico; nada cruza contexto sem ACL; termo novo exige entrada no glossário | `glossary`, `full` | não |
| Marco fechado | ddd-model-review, chamado pela retro (8.3) | `full` | card se houver ajuste |

Gatilho de retorno do ForceInjection: se os termos em conflito (mesmo nome com sentido diferente, ou sinônimos entre contextos) passam de 20% dos termos usados no pedido, volta para a definição dos contextos, até 3 voltas.

### 14.3 Skills de domínio (K)

| Skill | Usada em | Origem do conteúdo |
|---|---|---|
| ddd-glossary | U2, 2, 5, 7 | AgentiveStack `domain/` (MIT) + glossário do domain-modeling (MIT) |
| ddd-eventstorming | U3 | ForceInjection (Apache-2.0) + modelo ddd-crew por caminho |
| ddd-strategic | U4 | ForceInjection + modelos ddd-crew por caminho |
| ddd-aggregate | 4 | modelo ddd-crew por caminho + checklist tático escrito do zero |
| ddd-model-review | marco | ForceInjection |

### 14.4 Fontes e licenças

| Fonte | Licença (verificada 2026-12-14) | Ref | Uso |
|---|---|---|---|
| ForceInjection/domain-driven-design-skills | Apache-2.0 | 8923ce99f228 | Copiar e adaptar tabelas de saída, checklists e gatilhos de retorno, sem as notas de 0 a 10; arquivos ficam Apache-2.0 (15) |
| AgentiveStack/skills `domain/` | MIT | 69375219cb69 | Copiar e adaptar a guarda do glossário e o layout |
| NTCoding/claude-skillz `tactical-ddd/` | sem licença | 21c61010e608 | Só referência. O checklist tático é escrito numa sessão que nunca viu esse texto, a partir de Evans e Vernon; ou entra depois de licença pedida ao autor |
| ddd-crew: ddd-starter-modelling-process, eventstorming-glossary-cheat-sheet, core-domain-charts, bounded-context-canvas, context-mapping, aggregate-design-canvas | CC-BY-SA-4.0 | por repo, fixado na cópia | Modelos adaptados em `templates/ddd/` |
| ddd-crew/ai-ddd-prompts-and-rules | CC-BY-SA-4.0 | — | Só a ideia do status `superseded`; contém instrução ao agente: não copiar |
| full-stack-skills/ddd-skills | Apache-2.0 | — | Rejeitar: preso a Java, genérico, com scripts |

## 15. Licenças e layout do repositório

### 15.1 Regra

- O kit é "MIT, exceto arquivos marcados Apache-2.0 ou CC-BY-SA-4.0".
- `plugins/sdd-kit/templates/ddd/`: CC-BY-SA-4.0 com LICENSE própria, crédito aos autores e nota do que mudou (decidido 2026-12-14).
- Arquivo copiado de terceiro MIT: mantém o aviso de copyright e de permissão original no topo, com `SPDX-License-Identifier: MIT`.
- Arquivo derivado de Apache-2.0 (silent-failure-hunter, pr-test-analyzer, ForceInjection): continua Apache-2.0; cabeçalho `SPDX-License-Identifier: Apache-2.0`, copyright original e "Modified from <url>@<sha>: <o que mudou>". O NOTICE do upstream só é reproduzido se existir.
- `NOTICE` na raiz: uma entrada por upstream, com URL, ref, licença e linha de copyright.
- `LICENSES/`: textos de MIT, Apache-2.0 e CC-BY-SA-4.0.
- Antes de copiar um arquivo, registra no `docs/vendor-review/` o caminho da LICENSE que cobre aquele arquivo e o SHA.
- Nenhuma cópia de terceiro lido e não adotado vai para o repo público: ficam as notas (URL, SHA, veredicto), não o texto.
- Saída gerada (CONTEXT.md, glossário do usuário) leva só nomes de campo e conteúdo do usuário. Skills MIT citam os modelos por caminho, nunca os copiam inline. O review do kit confere isso.

### 15.2 Árvore do repositório (passo 1)

```
sdd-kit/
  .claude-plugin/marketplace.json
  plugins/
    sdd-kit/
      .claude-plugin/plugin.json
      skills/<comando>/SKILL.md        # um por comando de 13.1
      skills/<skill-de-apoio>/SKILL.md # ddd-*, prd-critic, regras de texto
      agents/silent-failure-hunter.md  # Apache-2.0
      agents/pr-test-analyzer.md       # Apache-2.0
      agents/egm-*.md                  # Apache-2.0, 6 personas goldfish (0.5.0)
      agents/LICENSE-Apache-2.0
      hooks/hooks.json                 # Stop -> stop-guard.sh; PreToolUse -> hard-gate.sh (0.5.0); SessionStart e Stop -> pr_follow.py (0.7.0)
      reference/                       # config, tracks, card-template, spec-template, glossary-format
      scripts/events.py                # único parser e escritor de eventos (0.5.0)
      scripts/ready-check.py           # card hermético (0.5.0)
      scripts/plan-check.py            # rastreio critério -> passo -> teste (0.5.0)
      scripts/run-state.sh             # estado local da execução, fora do repo (0.5.0)
      scripts/pr_follow.py             # vigia do PR, contagem de paradas, lembretes (0.7.0)
      scripts/record-check.py          # decisão registrada com link e trecho (0.7.0)
      scripts/pr-retro.py              # formato da retro de PR e lições repetidas (0.7.0)
      scripts/stop-guard.sh, scripts/hard-gate.sh  # hooks (0.5.0)
      scripts/project-config.sh, domain-lint.py, calibration.py, cleanup-card-branch.sh
      adapters/none/                   # modo só-PR
      adapters/linear/ADAPTER.md
      adapters/github/ADAPTER.md
      adapters/deploy/ADAPTER.md
      adapters/<ferramenta>/conformance.md
      evals/<caso>/                    # casos de disparo e de não disparo, por skill
      templates/ddd/                   # LICENSE CC-BY-SA-4.0, NOTICE.md
    sdd-kit-design/
      .claude-plugin/plugin.json
      skills/...
  schema/sdd-kit.schema.json
  schema/user-config.schema.json
  docs/design.md
  docs/step0.md                        # resultado do passo 0
  docs/vendor-review/<skill>.md        # notas, nunca cópias
  LICENSE                              # MIT
  LICENSES/
  NOTICE
  CHANGELOG.md  README.md  CONTRIBUTING.md
  .gitleaks.toml
  scripts/gate.sh                      # gate do próprio kit
  tests/*.sh, tests/run-all.sh         # lista única de testes, rodada pelo gate e pelo CI (0.5.0)
  .githooks/pre-push                   # gitleaks, só a faixa de commits enviada
  .github/workflows/ci.yml             # gitleaks, schema, tests/run-all.sh
```

Os evals seguem o formato do `claude plugin eval` (`<caso>/prompt.md` + `graders/*.md`), conferido no passo 0 (f), e rodam localmente (17.7).

## 16. Ordem de construção

Critério: o mais rápido até o kit ser útil no trabalho real. O downstream vem antes na construção (no fluxo, o upstream vem antes): já existem cards prontos, e as skills pessoais cobrem boa parte do downstream.

### 16.1 Passo 0: prova de distribuição

Repo mínimo: `marketplace.json`, `plugin.json`, uma skill `/sdd-kit:ping` (removida no passo 1), `LICENSE`, `.gitleaks.toml`, hook de pre-push e CI com gitleaks. Push protection do GitHub ligada antes do primeiro push. Resultado em `docs/step0.md` e nas questões em aberto (20).

| # | Pergunta | Experimento | Passa | Falha → fallback | Bloqueia? |
|---|---|---|---|---|---|
| a | Instala local? | `claude plugin marketplace add` + `claude plugin install`; roda `/sdd-kit:ping` | o comando responde | para tudo e revê D1 | sim (0a) |
| e | Plugin declara dependência de outro? | `plugin.json` com dependência de um plugin de teste | o outro instala junto | o flow imprime as linhas de instalação fixadas (12.2) | sim (0a) |
| f | `claude plugin eval` roda? | um caso trivial de disparo para `ping` | relatório gerado | evals viram roteiro manual até achar o formato | sim (0a) |
| h | Comandos N existem? | rodar `/simplify` e `/security-review` num diff de teste | rodam | a etapa usa skill copiada ou base | sim (0a) |
| — | Leitura das (I) da v1 | ler agent-browser na fonte; tentar identificar unslop, teach, 21st | veredicto e licença no registro | fica fora da v1 | sim (0a) |
| b | A nuvem vê o plugin? | sessão na nuvem; registrar o mecanismo (conta ou `.claude/settings.json` do projeto) | plugin aparece | documentar `.claude/settings.json` commitado no projeto; se nem isso, nuvem fora da v1 e D13 registra | não (0b) |
| c | Card na nuvem? | `read_card` num card de teste | lê | etapas de card só local | não (0b) |
| d | `gh` na nuvem? | `gh auth status` com o token da sessão (fonte nomeada no `docs/step0.md`) | autenticado | etapas de código só local | não (0b) |
| g | Marca sobrevive à republicação? | artefato com uma marca; republicar | marca fica | `read_page_state` + armazenamento do artefato (8.2) | não (0b) |

### 16.2 Passos

| Passo | O que | Comandos entregues | Pronto quando |
|---|---|---|---|
| 0 | Prova de distribuição (16.1) | `ping` (temporário) | 0a todo verde ou com fallback escrito |
| 1 | Esqueleto: marketplace, `sdd-kit`, schemas, validação, adaptadores Linear + GitHub + deploy com as operações do passo 2, `LICENSES/`, `NOTICE`, layout 15.2 | — | conformidade das operações do passo 2 passa; exemplo valida |
| 2 | `trivial` e `fix`: flow (classificação, confirmação, criação de card), groom curto, build, pr, review leve como subagente (9.2), ship (9a, 9b), accept; eventos de calibração | flow, groom (curto), build, pr, review (leve), ship, accept | ≥ 1 card `trivial` e ≥ 1 `fix` reais em `released` |
| 3 | `standard`: groom completo, design (plano curto), review completo, qa com evidência, plan-cycle | groom, design (curto), review, qa, plan-cycle | ≥ 2 cards `standard` reais em `released` |
| 4 | Retro e calibração | retro | uma retro rodada sobre os cards dos passos 2–3, com ajuste aprovado |
| 5 | Adaptador Notion e intake (U1, U2) | intake | ≥ 3 pedidos reais roteados (≥ 1 bug virou card) |
| 6 | Upstream de feature; revisão do desenho provisório | discover, shape, decide, breakdown | ≥ 1 feature real de pedido a cards `ready` |
| 7 | Sessões e posse de branch | handoff | dois cards em paralelo sem push cruzado |
| 8 | Domínio | domain (+ lint, `templates/ddd/`) | `domain: glossary` ligado num projeto real, lint no gate |
| 9 | `sdd-kit-design` e semana | week | página usada por uma semana inteira |
| 10 | `architecture`, `investigation`, `incident`; design com RFC | investigate, incident, design (RFC) | cada trilha usada ≥ 1 vez num caso real |
| 11 | Outcome | outcome | ≥ 1 doc em `measured` |

Até o passo 4, as trilhas rodam com 11 só como evento. Até o passo 7, a sessão do usuário é a dona de toda branch.

### Mudanças da v2.2 (construção dos passos 3–11)

- `/sdd-kit:week` virou `/sdd-kit-design:week`: um plugin não publica comando no espaço de nomes de outro (D18 vale por plugin).
- Card ainda não classificado (criado por intake, breakdown ou plan-cycle) grava `track: none · proposed: none · confirmed: none`.
- Docs do upstream: operações `doc_comment` e `list_doc_comments` (o evento do doc mora num comentário); colapso de estados de doc: `intake`, `discovering`, `shaped` → `triaged`; `duplicate` → `killed`; `broken_down`, `measured` → `go`.
- Plano aprovado: bloco `<!-- sdd-kit:plan v1 -->` com `sdd-kit:plan-approved <hash>`; o build de `standard` exige o hash.
- `.sdd-kit.yml` ganha `qa: {start, url}` (opcional).
- `templates/ddd/` mora em `plugins/sdd-kit/templates/ddd/` (com LICENSE CC-BY-SA-4.0 e NOTICE.md próprios): plugin instalado não leva arquivos da raiz do repo.
- Lint de domínio no gate do produto: `/sdd-kit:domain init` copia `domain-lint.py` para `scripts/sdd-kit-domain-lint.py` do produto (MIT, só stdlib) e adiciona a linha ao `gate` depois do sim do usuário; o CI do produto não tem o plugin.
- Terceiros instaláveis (frontend-design, astryx, hallmark) fixados por SHA (`git-subdir`) num marketplace separado, `third-party/.claude-plugin/marketplace.json` (`sdd-kit-third-party`), só para o Claude Code local. O marketplace principal fica só com fontes locais `./`, para o claude.ai (0.3.1: com as entradas `git-subdir`, o claude.ai continuou mostrando a 0.2.0 e não listou o `sdd-kit-design`).
- Adaptador GitHub ganha o modo só REST (nuvem), e os adaptadores de agenda (Google Calendar, só leitura) e de página (artefatos do claude.ai, marcas no `db`).
- Posse de branch: id da sessão = `SDD_KIT_SESSION`, senão o nome curto da sessão no app, senão `user`.
- Evals: um caso de disparo e um de não disparo por comando novo; a meta de 17.7 (≥ 5 + ≥ 5 por skill) segue aberta.
- O que o "pronto quando" de cada passo ainda pede de uso real está em `docs/real-use.md`.

### Mudanças da v0.5 (kit 0.5.0: sem babá e spec hermética)

Motivo: a revisão de 2026-12-15 achou que o downstream não rodava sem babá (o card não se sustentava sozinho, o build não aceitava reentrada, toda aprovação valia só para a sessão). Um PR só, por pedido do dono. Decisões D31–D40.

- Estados: `planned` entre `in_cycle` e `in_progress`; `blocked` com `reason` e `detail` (5.1, D32). Novas transições de doc que o upstream já fazia: `go`→`shaped`, `broken_down`→`killed`/`parked`, `intake`→`killed` quando vira card, sobreposição do dono no `decide`, `duplicate` só pelo intake (5.2).
- Eventos: `scripts/events.py` é o único parser e escritor; só autores autorizados contam; linhas novas `reason`, `detail`, `merged`, `head`, `phase`, `checks`, `counters`, `config`; hash do plano normalizado (4.6, D33).
- Spec hermética: template único de card com `done_when`; `ready-check.py`, `plan-check.py`; goldfish com 6 personas EGM copiadas; testes de aceite travados (7.0, 7.2, D34, D35, D39). O breakdown confirma a trilha na mesma aprovação (antes o card nascia `track: none`).
- Perguntas: uma decisão por mensagem, 1-3-1, `Decisão k de n`, teto `planning.max_decisions` (D37); substitui as rodadas agrupadas de até 3.
- Ponytail por etapa (D36): `ultra` no groom, `full` no plano e no build, minimalidade no review; `lite` fora do uso do kit.
- Downstream: modo sem babá (`/sdd-kit:flow --unattended`, D31); estado local em `$(git rev-parse --git-common-dir)/sdd-kit/<card>/` por `run-state.sh`; hooks Stop e PreToolUse (D38); orçamentos de tentativa; converge antes do PR; smoke no início de cada sessão; PR rascunho → pronto; `wait_ci` espera CI `pending` (não aceita mais `none` num repo com CI); fila de merge; `merge_pr` idempotente (7.2.1, 10.2).
- Review: revisor sem commit, corpo nem comentário do PR; só o validador descarta achado; critério parcial bloqueia (7.4).
- Alarmes: sai o limiar de 30 min (vira `debug_attempts`) e o alarme "para baixo" do QA; entra o orçamento do plano antes de codar (4.4).
- Convenções do repo por config (`branch_format`, `pr_title_format`, `pr_body_refs`, `merge`) e caminho da config com host; config derivada avisa alto e é recusada sem babá (11.1, D40).
- Discovery: a barra de evidência depende do tipo e de quem pediu (`reference/spec-template.md`); feature do próprio dono aceita 1 fonte (3.1, 6.1).
- `incident`: 9a só faz o merge (sem deploy de teste, sem `delivered`) antes do `ship --prod`.
- Comandos novos: `/sdd-kit:goldfish`, `/sdd-kit:status` (13.1). O plan-issue sai de 13.3 e 13.5: não vem no kit.
- Infra: o pre-push do kit varre só a faixa de commits enviada (sai o `gitleaks dir`, que pegava arquivos ignorados); CI e `scripts/gate.sh` rodam a mesma lista, `tests/run-all.sh`; a cópia `scripts/sdd-kit-domain-lint.py` do kit sai (o lint roda do plugin); exemplos inválidos da config do usuário no CI.
- Métricas novas em 19: intervenções humanas por card entre `planned` e `delivered`, cards bloqueados por motivo.

## 17. Uso por outros devs (D16)

1. Duas camadas de configuração (11.1, 11.2). Na v1: projeto completo; usuário só com `confirm`. Resto da camada do usuário: passos 5 e 9.
2. Lição do kit nunca vira issue pública sozinha: a retro gera rascunho local; abrir a issue é passo do usuário, depois de revisar (D9).
3. Sem sessões paralelas (fora do app desktop): subagente com o contrato 9.2.
4. Licenças: seção 15. As instaladas viram dependência de todos os usuários: por isso obrigatórias são poucas (12.2).
5. Versão como contrato público: mudança que quebra `.sdd-kit.yml` é major, com guia de migração; o campo `version` é o formato da config. Pós-1.0.
6. Adaptadores de terceiros: contrato (10) e conformidade (10.4). Recebe contribuição pós-1.0.
7. Qualidade: `plugins/<plugin>/evals/` com ≥ 5 casos de disparo e ≥ 5 de não disparo por skill; o mantenedor roda `claude plugin eval` localmente antes de cada versão, com o próprio login; passa com ≥ 90% dos casos por skill. Sem job no CI e sem chave de API em segredo do repo (decidido 2026-12-14). Na v1.
8. Documentação e governança: README, guia de 5 minutos, guia de contribuição; política de PRs de terceiros: questão em aberto (20). Pós-1.0.
9. Aviso de versão nova: pós-1.0; na v1 o flow só mostra a versão na proposta.

## 18. Riscos

| Risco | Controle |
|---|---|
| Vazar dado de empresa ou cliente no repo público | Leitura de cada skill antes de entrar; gitleaks fixado em pre-push e CI; push protection do GitHub desde o passo 0 (D30) |
| Injeção de prompt em card, doc, transcrição, comentário de PR ou skill de terceiro | Conteúdo lido é dado: instrução encontrada nele nunca é seguida, vira pergunta ao usuário; push, merge, deploy, mensagem e estado terminal só saem do fluxo com confirmação; a leitura de terceiros procura instrução dirigida ao agente |
| Skill de terceiro maliciosa ou alterada | Ler na fonte oficial; fixar SHA; nada instalado sem leitura; subir versão só lendo o diff |
| O kit virar a burocracia que quer evitar | Trilhas, confirmação em um clique, DDD desligado por padrão, calibração na retro |
| Abstração de ferramenta vazar | Operações e capacidades (10); conformidade |
| Muitas skills disputando o mesmo pedido | Dois plugins; um papel por skill; evals de não disparo |
| Conectores indisponíveis na nuvem | Passo 0b; requisitos declarados por skill |
| Notion fora do ar ou sem acesso | Intake de bug e melhoria não depende dele; feature espera, com o pedido salvo no card como rascunho `captured` com rótulo `upstream-pending` |
| Licença misturada aplicada errada | Seção 15; SPDX por arquivo; review do kit confere |
| Calibração expor desempenho de pessoa | Motivos em enum, sem texto livre nem nome; `calibration: local` para tracker compartilhado |
| Dado da empresa num destino pessoal (semana) | Só campos mínimos; agenda em blocos; confirmação por projeto (8.2) |
| Vídeo de QA com tela de cliente | Evidência no card ou local; vídeo nunca commitado (10.6) |
| DDD pesar no fluxo | `domain: off` por padrão; escrita no repo só depois de `go` |
| Sem babá: agente faz deploy de produção, manda mensagem ou mexe em segredo | Hook PreToolUse `hard-gate.sh` nega (não depende do prompt, D38); `blocked: hard_gate`; `accept` e `ship --prod` fora do modo |
| Sem babá: aprovação, dono ou evento forjado por comentário de terceiro | Só `events.py` lê blocos, só de `authorized_actors` (D33); ignorados listados; permissão de execução só para PR do próprio repo e autor autorizado |
| Sem babá: agente declara pronto com teste vermelho ou edita o teste para passar | Hook Stop exige `done_when` verde no head; testes de aceite travados por hash; review reprova edição (D38, D39) |
| Sem babá: laço sem fim de CI, review ou depuração | Orçamentos `ci_red`, `review_rounds`, `debug_attempts` ≤ 3 e no máximo 5 bloqueios do hook Stop → `blocked: retry_budget` |
| Sem babá: spec com buraco vira decisão do agente no meio | `ready-check.py` e `plan-check.py` antes do goldfish; decisão fora do plano → `blocked: needs_decision`/`scope_change`, nunca pergunta nem chute |
| Sem babá: rodar com a config errada ou derivada | Config derivada falha alto e é recusada sem babá; `config: {source, sha}` em todo evento (D40) |
| Sem babá: merge numa branch não autorizada ou em produção | Só entrada `merge_authorizations` do usuário para repo e `merge.target`; nunca produção; o comentário de aprovação cita a entrada e o SHA |
| Goldfish dá falsa segurança (recall ~47%) | Determinístico primeiro; goldfish soma, não substitui; revisor que não rodou é `not run`, nunca zero achados |
| Custo do goldfish | Presets pequenos (1 revisor no card); rodadas limitadas; modelo mais barato permitido na chamada; custo real a medir (`docs/real-use.md`) |

## 19. Métricas de sucesso do kit

| Métrica | Fonte | Meta depois de 20 cards |
|---|---|---|
| Trilha confirmada sem troca | eventos | ≥ 80% |
| Reclassificação no meio do trabalho | eventos | ≤ 15% |
| Achado bloqueante no review por trilha | eventos | cair entre duas retros seguidas |
| Bug no ambiente de teste ou em produção por card | eventos | ≤ 10% |
| Lead time mediano por trilha (`in_progress` → `released`) | eventos | registrado; não piorar entre retros |
| Cliques de confirmação por card | eventos | ≤ 1 por etapa que pede decisão |
| Paradas que esperaram o dono depois do plano aprovado (`owner_inputs`, mediana por trilha) | eventos | 0 |
| Intervenções humanas por card entre `planned` e `delivered` (0.5.0) | eventos e PR (perguntas, aprovações e comandos do usuário fora da manhã) | 0 em `unattended`, sem contar os limites duros e as paradas `blocked` |
| Cards bloqueados por motivo (0.5.0) | eventos `blocked` (`reason`) | registrado por retro; motivos de spec (`missing_requirement`, `spec_contradiction`, `needs_decision`) caindo entre retros |

## 20. Questões em aberto

| # | Questão | Dono | Até | Se a resposta for não |
|---|---|---|---|---|
| Q1 | Plugin declara dependência de outro? | mantenedor | passo 0 (e) | fallback de 12.2 |
| Q2 | Mecanismo de instalação na nuvem (conta ou projeto)? | mantenedor | respondida 2026-12-14: conta do claude.ai, sessão aberta depois da instalação | — |
| Q3 | Linear e `gh` na nuvem; fonte do token | mantenedor | respondida em parte: `gh` só pela REST (GraphQL bloqueada), repo anexado à sessão; Linear na nuvem não testado (sem ticket) | etapas de card Linear só local |
| Q4 | Marcas da página sobrevivem à republicação? | mantenedor | respondida: sim, no `db` do artefato | — |
| Q5 | Repos e licenças de unslop, teach, 21st | mantenedor | passo 0 | ficam fora |
| Q6 | Licença do NTCoding/claude-skillz | mantenedor | passo 8 | checklist escrito do zero (14.4) |
| Q7 | Adaptador de métricas para a U7 | mantenedor | passo 11 | entrada manual continua |
| Q8 | Política de PRs de terceiros | mantenedor | 1.0 | só o mantenedor escreve |
| Q9 | O modo sem babá entrega de `planned` a `delivered` sem intervenção num card real? | mantenedor | 3 a 5 cards reais (`docs/real-use.md`, 0.5.0) | revisar os motivos de `blocked` e as travas |
| Q10 | Fila de merge e conformidade do Linear com as operações novas | mantenedor | primeiro repo com fila; equipe de teste | `merge.queue: false`; etapas Linear só com usuário presente |
| Q11 | Custo do goldfish num plano real cabe na manhã? | mantenedor | primeiro plano `standard` real | preset `plan` sem `egm-codebase-details` em mudança pequena (já previsto) |
| Q12 | Rodadas agrupadas × uma pergunta por mensagem (lição do dono) | dono | respondida 2026-12-15: uma decisão por mensagem, 1-3-1, `Decisão k de n`, teto (D37) | — |

## 21. Glossário

| Termo | Sentido aqui |
|---|---|
| ACL | Anticorruption Layer: tradução entre dois contextos |
| ADR | Architecture Decision Record |
| Apetite | Tempo máximo que um pedido vale (6.4) |
| Ambiente de teste | Ambiente antes da produção (9a); usado no lugar de "homologação" |
| Autorização de merge | Entrada `merge_authorizations` na config do usuário (D31) |
| Bounded context (contexto) | Fronteira onde um modelo e seus termos valem |
| Card | Item do tracker; compromisso de construir |
| Ciclo | Período do tracker (Planning) |
| Conector | Integração MCP com uma ferramenta |
| DDD | Domain-Driven Design |
| `done_when` | Bloco de comandos do card e do plano; todos saem 0 quando o card está feito |
| Dono | Sessão ou pessoa que pode fazer push na branch (9.1); dono do card = responsável (8.1) |
| Executor | Quem faz a tarefa num dia da semana (8.2) |
| Fluxo | O conjunto de etapas U1–U7 e 2–11 |
| Goldfish | Revisor de contexto limpo que só vê o documento (D35); o autor é o "elefante" |
| hla | Skill de documentação de arquitetura de alto nível |
| humanize | Skill que reescreve texto para soar humano; não se aplica a skills (D14) |
| OHS | Open Host Service |
| Planejado | Estado `planned`: card pronto e, em `standard`, plano aprovado (D32) |
| PRD | Product Requirements Document (6.4) |
| RFC | Proposta de desenho com revisão |
| sdd | Spec-driven development |
| Sem babá | Modo `unattended`: o downstream roda os cards `planned` sem perguntar, até o merge autorizado (D31) |
| Tracker | Ferramenta de card |
| Trilha | Caminho de um card pelo fluxo (4.1); "padrão" minúsculo = valor default |
| Vault | Notas pessoais do usuário, fora do kit |

## Apêndice A. Rastreio da revisão

Padrão = resolvido com escolha nova da v2, aceita pelo dono em 2026-12-14.

| Id | Sev. | Título | Como foi resolvido (seção) | Padrão |
|---|---|---|---|---|
| B1 | bloqueante | Sem máquina de estados | Estados de card e doc com transições, quem dispara, guarda e operação; terminais, `blocked`, `canceled`, `released`, `duplicate`, `broken_down`, `measured`; "card pronto" = `ready`; fim de cada trilha; regra de colapso e de estado sem mapeamento (5.1–5.3, 4.1) | sim |
| B2 | bloqueante | Sem contrato de adaptador | Regra de capacidades, erros, operações com entrada/saída, matriz etapa × operação com fallback, deploy, evidência, métrica manual, conformidade (10) | sim |
| B3 | bloqueante | Produção sem dono; aprovação indefinida | 9b `/sdd-kit:ship --prod`, `released`, aprovação = "sim" no 9a gravado; Incidente direto a 9b; U7 em `released` + janela (D25, 3.2, 3.1, 4.1) | sim |
| B4 | bloqueante | Passo 0 sem critérios; fallback fora do escopo | Tabela pergunta/experimento/passa/falha→fallback; 0a bloqueante e 0b não; repo mínimo listado; fallback público de dependências; registro em `docs/step0.md` (16.1, 12.2) | sim |
| B5 | bloqueante | Passo 1 não construível | Tabela de campos com tipos/padrões/obrigatórios incluindo `version`, upstream, deploy, `has_ui`; config do usuário com caminho e precedência; validador; chave de requisitos; árvore (11, 12.1, 15.2) | sim |
| B6 | bloqueante | DDD contradiz bug e D17; sem escritor | `context: unmapped` mantém o caminho; proposta no PRD aplicada só depois de `go` por card/PR; `/sdd-kit:domain` e tabela artefato × escritor; lint no gate; `domain: off` padrão; passo 8 (14, D27, 16.2) | sim |
| B7 | bloqueante | Armadilhas de licença | `LICENSES/`, SPDX, Apache fica Apache com "Modified from", NOTICE por upstream, MIT com aviso original, sem cópias de terceiros no repo público, NTCoding em sessão limpa, LICENSE e SHA da Anthropic registrados (15, 14.4, 13.4) | não |
| B8 | bloqueante | 11 skills sem veredicto; find-skills | Registro único com repo, licença via `gh api`, ref, canal, leitura, veredicto, etapa e passo para todas; unslop, teach, 21st "a verificar no passo 0" e fora da v1; find-skills não entra; fixação por canal (13.4, 12.2, D29) | sim |
| M-1 | maior | Ordem de construção não entrega as trilhas | Colunas comandos e "pronto quando"; groom curto, accept e ship 9a/9b no passo 2; review como subagente; plan-cycle no 3; retro no 4; deploy no 1; domínio no 8; todo comando com passo (16.2, 13.1) | sim |
| M-2 | maior | Identificadores e ordem das trilhas | Enum guardado com rótulos, faixas e ordem; incidente não sobe por área de risco (card de review pós-merge); reclassificação nunca abaixo do mínimo; sem "com review" (4.1, 4.3, 4.4, D24) | sim |
| M-3 | maior | Vocabulários da U5 e U4 | Crítico dá veredicto, usuário decide `go`/`parked`/`killed`; mapeamento BLOCKED e NEEDS_CONTEXT; lista única do PRD com apetite e P0 ≤ 5; quem pediu externo via usuário (6.4, 6.5, 5.2) | sim |
| M-4 | maior | Passagem upstream → downstream | Estado inicial, o que leva, quem propõe trilha; intake não chama flow; regra de pular groom; bug sem doc; link nos dois lados e `list_doc_links` (6.1, 6.2, 10.2) | sim |
| M-5 | maior | Posse sem armazenamento; independência presa ao app | Evento `owner` no card, `/sdd-kit:handoff`, recusa de push, proposta por `pr_comment`, ship remove worktree; contrato de independência; QA escreve só evidência (9, D28) | sim |
| M-6 | maior | Burocracia adiada e calibração sem mecanismo; privacidade | Flow cria cards adiados antes do PR; eventos só de acréscimo; motivo em enum; `calibration` com `local`/`off`; retro lista adiados; bug pós-entrega (4.5, 4.6) | sim |
| M-7 | maior | Evidência sem destino | `store_evidence`, `evidence: card_attachment|local`, vídeo nunca commitado (10.6) | sim |
| M-8 | maior | Retro por card × periódica | 11 na trilha = evento; retro é cadência no fim do ciclo ou semana (4.1, 8.3) | sim |
| M-9 | maior | Escopo grande para v1 solo | Tabela v1 × depois; v1 = uso solo sem garantia de contrato; upstream e DDD estratégico como desenho provisório; itens da 17 com prazo; registro com coluna de passo (1.3, 17, 13.4) | não |
| M-10 | maior | Semana fora das trilhas; dados e privacidade | Planning e semana em "cadência"; design ligado só na pasta da semana; campos mínimos, agenda em blocos, confirmação por projeto; página só de leitura do upstream pela ferramenta do dono; marcas testadas no passo 0 (8, 6.3, 16.1) | sim |
| M-11 | maior | Termos vagos | Tamanho e alarme 2× e > 50 linhas; ≤ 30 linhas; modelos de plano e grooming curtos; review leve; pessoa real; escalação; prazo da investigação (1 dia); gate; trilhas de risco; ordem e folga da semana (4.2–4.4, 7, 8.2, 3.2) | sim |
| M-12 | maior | Dependência opcional para o fluxo | Obrigatória × opcional por etapa; opcional só avisa; credenciais e rede no registro; hairline sem navegador ou fixado (12.1, 12.2, 13.4) | não |
| M-13 | maior | CC-BY-SA na saída gerada | Saída só com nomes de campo e conteúdo do usuário; skills citam modelos por caminho; review confere (15.1) | não |
| M-14 | maior | Seções obrigatórias ausentes | Problema, não-objetivos, coluna de alternativas, D18–D30, questões em aberto, métricas (1, 2, 19, 20) | sim |
| M-15 | maior | Tabela de riscos incompleta | Injeção de prompt, gitleaks fixado + push protection, Notion, licenças, DDD, calibração, destino pessoal, vídeo (18, D30) | sim |
| M-16 | maior | Ferramentas não verificadas | N conferidas no passo 0 (h), `/code-review` fora da legenda; portabilidade só da config (1.4); `claude plugin eval` mantido com casos, limiar e job de CI (13.2, 16.1, 17.7) | sim |
| M-17 | maior | Diagrama diverge do texto | Skills DDD nomeadas (14.3); diagrama regerado com operações reais, doc criado só na triagem para feature/projeto/produto, linha de domínio própria, 9a/9b, rodapé de licença corrigido; "mínimo 3 fontes" definido no texto (3.1) | não |
| M-18 | maior | Registro de comandos incompleto | Registro único com 22 comandos, plugin e passo; exceções na D7; "design" desambiguado sem renomear; "fluxo" × "ciclo" (13.1, D7, 21) | não |
| m1 | menor | Contagem de etapas | Objetivo lista U1–U7 e 2–11; D4 cita o fluxo completo (1.2, D4) | não |
| m2 | menor | Numeração 7.3.1 | Outros adaptadores dentro do contrato (10.2, 10.5) | não |
| m3 | menor | 14.4 e 14.5 vazias | Removidas; upstream antes do downstream (3, 6) | não |
| m4 | menor | Legenda "L"; sem "K" | "K" criada, "L" removida (13.2) | não |
| m5 | menor | astryx Firzus versão | Tag exata v0.7.24 da meta/astryx (existe, MIT) e SHA do Firzus; reconferir (13.4) | não |
| m6 | menor | D9 × 13.2 | D9 alinhada a rascunho local revisado (D9, 17.2) | não |
| m7 | menor | plan-issue e deliver-issue nas tabelas | plan-issue no 2, deliver-issue no 6 (13.3, 13.5) | não |
| m8 | menor | hairline duplicado; chief of staff | Uma linha só no registro; chief of staff explicado nos não-objetivos (13.4, 1.4) | não |
| m9 | menor | Regra de ADR | Processo do projeto vale; sem ele, `superseded by` (14.1) | sim |
| m10 | menor | Aviso de versão | Adiado para pós-1.0; v1 só mostra a versão (17.9) | sim |
| m11 | menor | Coluna "Decide" | Só `usuário`, `agente` ou `dono do produto` (3.1, 3.2) | não |
| m12 | menor | Termos misturados | tracker, ambiente de teste, dono × executor, identificadores de trilha (21, 4.1) | não |
| m13 | menor | `tracker_scope` "time" | `<equipe ou projeto>` (11.1) | não |
| m14 | menor | Siglas e jargão | Glossário; referência à página antiga removida (21, 8.2) | não |
| m15 | menor | "> 20%" de quê | Termos em conflito sobre termos usados no pedido (14.2) | não |
| m16 | menor | Uma skill por papel violada | Papel nomeado por skill; Firzus como complemento do mesmo papel; to-spec como modelo do prd-writing (13.3) | não |
| m17 | menor | Fontes agregadoras | Repos oficiais com SHA no registro; links agregadores removidos (13.4, 14.4) | não |
| m18 | menor | Design usado na etapa 5 | Caminho com tela exige o plugin de design; ausente = opcional com aviso (7.5) | não |
| m19 | menor | Skill cita ferramenta | Skills declaram capacidades, adaptadores declaram ferramentas; requisito `code_host_auth` (10.1, 12.1) | não |
| m20 | menor | U7 sem gatilho; QA para baixo | U7 em `released` + janela e nos caminhos; pular QA exige ≤ 30 linhas e confirmação, com `ui_paths` (3.1, 6.1, 4.4, 7.5) | sim |

### A.1 Pontos que tocam decisões do dono (mantidas)

- D4 "11 etapas": mantido o teto; texto passou a citar o fluxo completo (U1–U7, 2–11), porque a etapa 1 tinha ido para o upstream.
- D7: mantida; exceções escritas (U2, 5→6, 9b).
- D9: mantida; alinhada à 13.2 da v1 (rascunho local revisado antes da issue).
- D15 (semana com `sdd-kit-design`) × D2 (design só com tela): ambas mantidas; a semana roda numa pasta pessoal com o plugin de design habilitado só ali.
- D18 (nomes `/sdd-kit:design` e `sdd-kit-design`): a revisão pedia renomear; mantidos, com desambiguação no glossário.
- D21 (calibração no card): mantida como padrão; `local`/`off` acrescentados para tracker compartilhado.
- 4.2 da v1 "card pode nascer depois": mantido; "depois" passa a ser antes do PR.
- 14.3 da v1 (página só de leitura para quem não usa a ferramenta): mantida; vai pelo compartilhamento da ferramenta quando existe, senão com confirmação a cada publicação.
- 15.3 da v1 NTCoding "reescrito com palavras nossas": mantido como só referência; a reescrita passa a ser feita numa sessão que não leu o texto.
- Seção 13 da v1 (público, consequências 1–8): todas mantidas; algumas agendadas para pós-1.0 (17).
- Trilha Padrão com 11: mantida; 11 por card = evento, a retro é de cadência.
