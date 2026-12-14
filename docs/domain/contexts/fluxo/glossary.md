# Fluxo

Linguagem do kit: como um pedido vira card e como um card anda até a produção.

## Language

**Card**:
A unidade de trabalho que anda pelo fluxo; no modo só-PR, o próprio pull request.
_Example_: `pr-4`, `ENG-123`.
_Avoid_: ticket, issue, tarefa
_Status_: active

**Trilha**:
O caminho de etapas que um **Card** percorre, escolhido pelo tamanho e pelo risco.
_Example_: `trivial`, `fix`, `standard`.
_Avoid_: track (no texto em pt-BR), tipo, modo
_Status_: active

**Estado do kit**:
O estado de um **Card** dado pelo **Evento** mais recente; o estado da ferramenta é só projeção.
_Example_: `in_review`.
_Avoid_: status, coluna
_Status_: active

**Evento**:
Bloco `sdd-kit:event` acrescentado ao **Card** a cada comando, nunca editado.
_Example_: `cmd: ship · state: delivered`.
_Avoid_: log, histórico
_Status_: active

**Dono**:
A sessão que pode dar push no branch de um **Card**, gravada na linha `owner` de um **Evento**.
_Avoid_: responsável, assignee
_Status_: active

**Gate**:
A lista de comandos do projeto que precisa sair com 0 antes de um **Card** seguir.
_Avoid_: checks, pipeline
_Status_: active

**Área de risco**:
Caminho ou assunto que, tocado por um **Card**, eleva a **Trilha** mínima para `standard`.
_Avoid_: zona crítica
_Status_: active

**Pedido**:
O que chega cru ao upstream, antes de virar doc ou **Card**.
_Avoid_: demanda, request
_Status_: active

**Ticket**:
_Status_: superseded → **Card**
