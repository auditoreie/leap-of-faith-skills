# Spec — <feature>

Task: <id ou link> · ADR: <número | nenhuma decisão nova> · Classe: <rotina | crítica (motivo)>

Síntese da tabela de decisões da entrevista: nada aqui é novo nem presumido. Sem caminho de arquivo
nem trecho de código, que envelhecem rápido; a decisão, sim.

## Problema e resultado esperado

<2 a 4 linhas, do ponto de vista de quem usa.>

## Critérios de aceite

Cada critério vira pelo menos um teste. Formato: dado / quando / então.

1. Dado <estado>, quando <ação>, então <resultado observável>.

## Requisitos por família

- **Regra de negócio:** <RN-NN tocada → como a feature a respeita> | nenhuma tocada
- **Segurança:** <RS-NN e temas de references/seguranca.md que se aplicam> · n/a — <motivo> para os que não
- **Qualidade:** seams confirmadas — <interface pública> · pega <o quê> · não pega <o quê>

## Decisões

| # | Decisão | Razão |
|---|---|---|
| D1 | | |

## Fora de escopo

- <o que esta entrega não faz>

## Rollout

Toggle: <nome, default-OFF> | n/a — <motivo> · Schema: <sim → plano de schema do repo (ex.: migracao-segura-prisma-mongo) | não>
