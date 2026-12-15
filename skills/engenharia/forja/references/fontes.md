# Fontes dos princípios e fronteira com as skills vizinhas

Lido só quando alguém pergunta de onde vem um princípio. Fontes abertas em 2026-12-10, fixadas no
commit lido para não mudarem por baixo.

## Matt Pocock — `mattpocock/skills` (commit `de544d8daf3a`)

| Skill | URL | O que entrou na forja |
|---|---|---|
| grilling (grill-me chama esta) | <https://github.com/mattpocock/skills/blob/de544d8daf3a/skills/productivity/grilling/SKILL.md> | Árvore de decisões, rodadas pela fronteira, recomendação em cada pergunta, "sim" aceita; fato é trabalho do agente, decisão é do usuário; não age antes da confirmação. Já era a base da `entrevistar`. |
| grill-with-docs | <https://github.com/mattpocock/skills/blob/de544d8daf3a/skills/engineering/grill-with-docs/SKILL.md> | Entrevista que já nasce gravando ADR: aqui, decisão arquitetural saída da entrevista vira ADR pelo project-ledger. |
| domain-modeling | <https://github.com/mattpocock/skills/blob/de544d8daf3a/skills/engineering/domain-modeling/SKILL.md> | Confrontar o que o dev diz com o registro existente (glossário, ADR) e apontar a contradição na hora: aqui, as âncoras RN/ADR viram nós da entrevista. |
| to-spec | <https://github.com/mattpocock/skills/blob/de544d8daf3a/skills/engineering/to-spec/SKILL.md> | Spec é síntese, sem nova entrevista; sem caminho de arquivo nem código na spec; seams de teste combinadas com o usuário. |
| tdd | <https://github.com/mattpocock/skills/blob/de544d8daf3a/skills/engineering/tdd/SKILL.md> | Teste só em seam confirmada; teste pela interface pública; antipadrões (acoplado à implementação, tautológico, fatiamento horizontal); fatias verticais, um teste por vez; respeitar ADRs da área. |

Divergência consciente: a `tdd` dele tira o refactor do loop e o empurra para a review. A forja mantém
o refactor logo após o verde (como Uncle Bob), porque o gate de qualidade roda em seguida.

## Robert C. Martin (Uncle Bob)

Ele publica skills de agente no GitHub. Lidas:

| Fonte | URL | O que entrou na forja |
|---|---|---|
| ub-mode (commit `3da62bf3fcfd`) | <https://github.com/unclebob/ub-mode/blob/3da62bf3fcfd/SKILL.md> | Teste que falha antes, falhando pelo motivo esperado, e a menor mudança que passa; "se o teste passaria com toda função retornando nada, jogue fora"; validar dado na borda e confiar dentro; refatorar = fixar o comportamento, mudar a estrutura, provar que não mudou; corrigir causa raiz, não esconder; unidades pequenas verificáveis uma a uma; manter registro das ações com motivo. |
| crap4clj (commit `e90be2e7aa02`) | <https://github.com/unclebob/crap4clj/blob/e90be2e7aa02/SKILL.md> | Ideia de gate de qualidade medido (complexidade × cobertura). Não virou gate comum: entra como comando no `.claude/gates.md` do repo que tiver ferramenta equivalente. |
| Acceptance-Pipeline-Specification (commit `accaa33d5033`) | <https://github.com/unclebob/Acceptance-Pipeline-Specification/blob/accaa33d5033/README.md> | Critério de aceite escrito como exemplo executável e mutação dos exemplos para provar que o teste está ligado ao código. Inspirou o formato dado/quando/então e a regra de valor esperado vindo de fonte independente; o pipeline Gherkin em si fica fora (é por projeto). |

Não foi encontrado material do Uncle Bob específico de segurança para agentes; a família de
segurança vem do OWASP (<https://owasp.org/Top10/>, ver `seguranca.md`).

## Fronteira com as skills do repositório

| Skill | Sobreposição | O que a forja acrescenta |
|---|---|---|
| entrevistar | Protocolo grill-me inteiro | Árvore já semeada pelas âncoras do repo (ADRs, RN, RS, seams); a forja chama a entrevistar, não a copia. Continua separada porque criar-task, desmond e /spec também a usam. |
| project-ledger | Registro de ADR | Decide quando nasce ADR (decisão nova ou contradição com ADR aceita); a escrita é do ledger. |
| rodar-testes | Camada, comando e limites da máquina | Disciplina de TDD (vermelho pelo motivo certo, fatias verticais) e casos de segurança obrigatórios. |
| julgar-pr | Scanner de bypass e review | Usa ambos como gates; não publica review. |
| despachar-dev | Nenhuma direta | Se o desenvolvimento for delegado, a ficha leva a spec e a matriz de rastreio como critério de pronto. |
