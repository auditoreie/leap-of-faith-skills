# Como adicionar um ADR (sem Claude Code)

ADR = registro curto de uma decisão de engenharia, versionado em `docs/adr/`. A task do ClickUp é a fonte de verdade do trabalho; o ADR linka a task e o PR.

**Quando criar:** mudança de arquitetura ou de segurança. Obrigatório em risco alto: dinheiro, autenticação, credencial, dados de vários clientes, schema ou migração, dependência nova de produção. Nesses casos quem aceita é o owner.

## Criar (no PR)

1. Garanta a task no ClickUp e copie a URL.
2. Copie `docs/adr/_modelo.md` para `docs/adr/proposto-<slug>.md` (slug em minúsculas com hífen, ex.: `trocar-fila-de-eventos`).
3. Preencha tudo, sem `{{...}}` e **sem comentário HTML (`<!--`) nas linhas de campo ou de Segurança** (o check reprova; observações vão em linha separada): título `# ADR-????: ...`, `Status: Proposto`, `Risco`, `Proposto por`, `Data de reavaliação` (em geral +6 meses), `Substitui` (`nenhum` ou `ADR-NNNN`), URL da task, `Decidido por: pendente`, `PR: pendente`.
4. Preencha **Segurança e LGPD**: os 7 itens. Não se aplica? `não se aplica: <motivo>`. Em branco, o check reprova.
5. Abra o PR, marque o checklist do template de PR e ponha a URL do PR no campo `PR`.
6. Valide: `bash scripts/check-adr.sh` (da raiz do repo).

## Aceitar (obrigatório antes do merge)

Quem faz o merge (dev ou bot de release) executa, um ADR por vez, depois da aprovação (o owner, se `Risco: alto`):

1. Atualize a branch com o destino: `git fetch` e `git merge origin/<destino>` (sem rebase nem force push).
2. `bash scripts/check-adr.sh docs/adr --proximo` → número livre, ex.: `0007`.
3. `git mv docs/adr/proposto-<slug>.md docs/adr/0007-<slug>.md`; título `# ADR-0007: ...`.
4. `Status: Aceito`, `Decidido por: <nome>` (risco alto: `Owner (<nome>)`), `PR:` com a URL. Se substitui outro ADR, ponha `Substitui: ADR-NNNN` e, no antigo, `Status: Substituído por ADR-0007`.
5. Linha no `docs/adr/README.md`: `- [0007 Título](0007-<slug>.md) — uma frase com a decisão`.
6. `bash scripts/check-adr.sh docs/adr --estrito` precisa dar `OK` **nessa árvore atualizada**. Commit, push e merge.

Se outro ADR entrou no destino depois do passo 1, volte ao passo 1: o número pode ter mudado. Não há como dois aceites ficarem com o mesmo número se cada um só mergeia após o passo 6 na árvore atual.

## Reavaliar

- `bash scripts/check-adr.sh docs/adr --vencidos` lista ADRs Aceitos com reavaliação vencida.
- Preencha **Resultado**: data, a decisão se confirmou (sim/parcial/não), o que mudou, ação. Manter: nova `Data de reavaliação`. Substituir: `Status: Substituído por ADR-NNNN`. Descontinuar: `Status: Descontinuado`.
- Fora isso, ADR Aceito não se edita.

## Status

`Proposto` · `Aceito` · `Substituído por ADR-NNNN` · `Descontinuado` · `Rejeitado`

## ADRs antigos fora do padrão

Não renumere. Liste os arquivos antigos em `docs/adr/LEGADO` (um nome por linha) e garanta que todos estão no índice.
