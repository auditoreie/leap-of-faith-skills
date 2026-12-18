# ADR à mão (sem Claude Code)

ADR = registro curto de uma decisão de engenharia, versionado no repositório em `docs/adr/`. A task do ClickUp é a fonte de verdade do trabalho; o ADR linka a task e o PR.

**Quando criar:** mudança de arquitetura ou de segurança. Obrigatório em risco alto: dinheiro, autenticação, credencial, dados de vários clientes, schema ou migração, dependência nova de produção. Nesses casos quem aceita é o owner.

## Criar (no PR)

1. Garanta a task no ClickUp e copie a URL.
2. Copie `templates/adr.md` para `docs/adr/proposto-<slug>.md` (slug em minúsculas com hífen, ex.: `trocar-fila-de-eventos`).
3. Preencha tudo, sem `{{...}}`: título `# ADR-????: ...`, `Status: Proposto`, `Risco`, `Proposto por`, `Data de reavaliação` (em geral +6 meses), URL da task, `Decidido por: pendente`, `PR: pendente`.
4. Preencha **Segurança e LGPD**: os 7 itens. Não se aplica? Escreva `não se aplica: <motivo>`. Em branco, o CI reprova.
5. Abra o PR, marque o checklist (`templates/pr-checklist.md`) e ponha a URL do PR no campo `PR`.
6. Valide: `bash scripts/check-adr.sh` (da raiz do repo; aceita o diretório como argumento).

## Aceitar (antes do merge)

Depois da aprovação (o owner, se `Risco: alto`) e com a branch atualizada (`git fetch` + rebase na main):

1. `bash scripts/check-adr.sh docs/adr --proximo` → imprime o número livre, ex.: `0007`.
2. `git mv docs/adr/proposto-<slug>.md docs/adr/0007-<slug>.md` e troque o título para `# ADR-0007: ...`.
3. `Status: Aceito`, `Decidido por: <nome>` (risco alto: `Owner (<nome>)`), `PR:` com a URL.
4. Adicione ao `docs/adr/README.md` uma linha: `- [0007 Título](0007-<slug>.md) — uma frase com a decisão`.
5. `bash scripts/check-adr.sh docs/adr --sem-provisorio` precisa dar `OK`. Commit e merge.

CI falhou com "número repetido"? Outro PR tomou o número: rebase e repita o passo 1 em diante.

## Reavaliar

- `bash scripts/check-adr.sh docs/adr --vencidos` lista ADRs Aceitos com reavaliação vencida.
- Abra o ADR e preencha **Resultado**: data, a decisão se confirmou (sim/parcial/não), o que mudou, ação (manter, substituir, descontinuar). Manter: ponha nova `Data de reavaliação`. Substituir: `Status: Substituído por ADR-NNNN` (o novo ADR nasce como acima). Descontinuar: `Status: Descontinuado`.
- Fora isso, ADR Aceito não se edita.

## Status

`Proposto` · `Aceito` · `Substituído por ADR-NNNN` · `Descontinuado` · `Rejeitado`

## Repositório com ADRs fora do padrão

Não renumere. Veja a seção "Migração" em `conventions.md`: o legado entra em `docs/adr/LEGADO` e no índice.

## CI

Copie `scripts/check-adr.sh` para o repo e `templates/ci-check-adr.yml` para `.github/workflows/check-adr.yml`. Cole `templates/pr-checklist.md` no template de PR.
