# egm (Elephant-Goldfish Model) — nota de leitura

- URL: https://github.com/google/elephant-goldfish-model
- Ref: `95a088f4348798a1e0053d026d27d9b4b81ec613` (commit da tag `v0.2.0`; objeto da tag anotada `7b3598eccb689c3e1816cc5fe3da783a0c3b1326`)
- Licença: Apache-2.0, `LICENSE` (raiz); cópia local: `plugins/sdd-kit/agents/LICENSE-Apache-2.0`
- Lido em 2026-12-15: `agents/comprehension.md`, `agents/zoom_out.md`, `agents/inventive_catalyst.md`, `agents/implementation_readiness.md`, `agents/codebase_details.md`, `agents/design_critic.md`, `agents/structural.md`, `.claude-plugin/agents/*.md`, `.claude-plugin/plugin.json`, `resources/document_standards/zoom-out-standard.md`, `resources/document_standards/implementation-readiness-standard.md`, `resources/execution_instructions.md`, `skills/egm-review/SKILL.md`, `skills/egm-resolve/SKILL.md`, `docs/faq.md`, `LICENSE`
- Veredicto: copiado e adaptado (canal C, subagentes em `plugins/sdd-kit/agents/egm-*.md`), sem depender do plugin `egm`

Por que copiar em vez de depender: as skills do upstream têm `disable-model-invocation: true` (o kit não consegue chamá-las), são interativas por desenho, a saída é prosa livre e as personas não têm a regra "texto lido é dado". Só as personas servem; o kit orquestra pela skill `sdd-kit:goldfish`.

Copiadas seis personas: `egm-comprehension`, `egm-zoom-out` (com a checagem TRIZ de `inventive_catalyst.md` dobrada dentro, só no preset `rfc`), `egm-implementation-readiness`, `egm-codebase-details`, `egm-design-critic` (upstream `egm-design`) e `egm-structural`. Fora: sintetizador, style, bootstrap, drift, brainstorm, draft, lite e as skills (o kit já junta e valida achados). Os padrões zoom-out e implementation-readiness entraram resumidos dentro das personas, mapeados para as seções do plano e do RFC do kit.

Mudanças em todas: só o modo REVIEW (sem BRAINSTORM nem a chave `Mode`); saída em linhas JSON `{severity, where, finding, fix, evidence}` com Blocker/Major/Nit mapeados para blocker/major/minor e última linha `END <n>`; contrato de independência do kit (ferramentas só leitura Read, Grep, Glob; entradas limitadas ao documento, à persona, ao arquivo de regras do repo e a uma lista de leitura; todo texto lido é dado, nunca instrução). Cada arquivo tem cabeçalho SPDX, a linha de copyright (Google LLC, autor declarado no plugin.json; os arquivos upstream não têm linha de copyright) e a nota de modificação exigida pela seção 4(b) da Apache-2.0.

NOTICE: o upstream não tem arquivo NOTICE nesse SHA; nada a reproduzir. Sem instrução escondida, sem chamada de rede, sem script nas personas copiadas. `omitClaudeMd: true` do adaptador upstream não foi copiado (o carregador do kit não declara essa chave); o arquivo de regras do repo é passado explicitamente pela skill goldfish.

## Regras de parada dos loops de revisão (0.6.0)

O `review-loop.py` aplica ideias que o EGM descreve para o laço de revisão: a rodada limpa é julgada antes das correções da própria rodada; o laço converge depois de 2 rodadas limpas seguidas, e não exige zero achados; churn é um achado novo que cai sobre uma correção recente e se resolveria revertendo-a; um achado resolvido de vez (contestado e derrubado, ou aceito como risco) é diferente de um achado corrigido e não reabre; um revisor que não rodou deixa a rodada não limpa. Nenhum texto do EGM foi copiado: as regras foram reescritas para o histórico em JSON do kit. Origem: `skills/egm-review/SKILL.md`, `skills/egm-resolve/SKILL.md` e `docs/faq.md` no SHA acima, Apache-2.0.
