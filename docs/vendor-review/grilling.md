# grilling — nota de leitura

- URL: https://github.com/mattpocock/skills
- Ref: `dc4eb4d7e5e8c7a6720fb10d7823984ad11b49bf`
- Licença: MIT, `LICENSE (raiz)`
- Lido em 2026-12-14: `skills/productivity/grilling/SKILL.md`
- Veredicto: copiado e adaptado (canal C)

Descrição restrita ao kit; o fim das rodadas devolve à etapa que chamou. Sem instrução escondida.

Mudança na 0.5.0: as rodadas com a fronteira inteira de decisões viraram uma decisão por mensagem, no formato 1-3-1 (problema, três opções, uma recomendação), numeradas "Decisão k de n" e limitadas por `planning.max_decisions`. Acima do teto, o agente decide como `Assumido:` para uma aprovação única. Termos em palavras simples; decisão anterior pode ser reaberta.
