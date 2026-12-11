# Gates de qualidade, segurança e regra de negócio — <nome-do-repo>

<!-- Lido pela skill forja; remova este comentário ao gerar o arquivo. Não renomeie os `##`, as colunas
nem os ids (RN-NN, RS-NN). Sem segredo (só nome de variável), sem `|` em comando (use script do repo),
toda regra com fonte. Regra sem teste automatizado vai como lacuna. -->

Versão: 1 · Atualizado em: AAAA-MM-DD · Dono: <papel, não nome de pessoa>

## Comandos

Um gate por linha. `Família`: `seguranca`, `qualidade` ou `negocio`. `Fase`: `pr`, `deploy` ou
`pr+deploy`. `Bloqueia`: `sim` reprova a fase quando falha ou não roda; `não` só registra.
`Quando`: `sempre` ou o glob de arquivos que dispara o gate.

| Id | Família | Comando | Fase | Bloqueia | Quando |
|---|---|---|---|---|---|
| lint | qualidade | `<pm> run lint` | pr+deploy | sim | sempre |
| typecheck | qualidade | `<pm> run typecheck` | pr+deploy | sim | sempre |
| test-unit | qualidade | `<pm> run test -- --maxWorkers=2` | pr+deploy | sim | sempre |
| build | qualidade | `<pm> run build` | deploy | sim | sempre |
| test-authz | seguranca | `<pm> run test -- --maxWorkers=2 <pasta-dos-testes-de-acesso>` | pr+deploy | sim | `src/**/*.controller.ts` |
| audit | seguranca | `<pm> audit --audit-level=high` | deploy | não | `package.json` |
| test-dominio | negocio | `<pm> run test -- --maxWorkers=2 <pasta-do-dominio>` | pr+deploy | sim | `src/<dominio>/**` |

## Regras de negócio

Invariantes de domínio. Uma por linha, verificável por teste, com fonte. A skill exige um teste para
cada regra que a mudança toca.

- RN-01 · <ex.: valor monetário é inteiro em centavos; nunca ponto flutuante> · fonte: <ADR-0003>
- RN-02 · <ex.: data de calendário ancorada no fuso do negócio pelo helper `<caminho>`> · fonte: <CLAUDE.md:42>

## Regras de segurança

Específicas deste repositório, somadas ao checklist comum da skill (`references/seguranca.md`).

- RS-01 · <ex.: toda rota sob `/admin` exige o guard `<nome>`; teste de acesso negado> · fonte: <ADR-0005>
- RS-02 · <ex.: consulta por recurso sempre filtra por `<tenantId>` do token; teste cruzando dois tenants> · fonte: <incidente ou task>
- RS-03 · <ex.: campos `<cpf>`, `<telefone>` nunca em log nem em resposta de listagem> · fonte: <política>

## Classe crítica

Caminhos que tornam a mudança crítica. Crítica exige `/julgar-pr` multi-agente e varredura do
Claude Security.

- `<src/payments/**>`
- `<src/auth/**>`
- `<prisma/schema.prisma>`

## Bloqueia deploy

Condições que impedem deploy mesmo com todos os comandos verdes.

- Gate com `Bloqueia: sim` falhou ou não rodou (exceção só explícita do usuário, escrita no PR).
- Regra RN ou RS tocada sem teste, salvo exceção aprovada e escrita no PR.
- Blocker aberto no `/julgar-pr`.
- Mudança de schema sem plano de rollout.
- <regra própria, ex.: feature nova sem toggle default-OFF>

## Autorização de deploy

Quem autoriza e por onde. A skill nunca faz push, merge nem deploy.

- Ambiente: <staging | produção> · Autoriza: <papel> · Como: <PR aprovado | comando da skill de deploy do repo>
