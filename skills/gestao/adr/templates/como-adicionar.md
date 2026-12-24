# Como adicionar um ADR (sem Claude Code)

ADR = registro curto de uma decisão de engenharia, versionado em `docs/adr/`. A task do ClickUp é a fonte de verdade do trabalho; o ADR linka a task e o PR.

**Quando criar:** mudança de arquitetura ou de segurança. Obrigatório em risco alto: dinheiro, autenticação, credencial, dados de vários clientes, schema ou migração, dependência nova de produção. Nesses casos quem aceita é o owner.

## Criar (no PR)

1. Garanta a task no ClickUp e copie a URL.
2. Copie `docs/adr/_modelo.md` para `docs/adr/proposto-<slug>.md` (slug em minúsculas com hífen, ex.: `trocar-fila-de-eventos`).
3. Preencha tudo, sem `{{...}}` e **sem comentário HTML nas linhas de campo ou de Segurança** (o marcador de abertura de comentário; o check reprova; observações vão em linha separada): título `# ADR-????: ...`, `Status: Proposto`, `Risco`, `Proposto por`, `Data de reavaliação` (em geral +6 meses), `Substitui` (`nenhum` ou `ADR-NNNN`), URL da task, `Decidido por: pendente`, `PR: pendente`.
4. Preencha **Segurança e LGPD**: os 7 itens. Não se aplica? `não se aplica: <motivo>`. Em branco, o check reprova.
5. Abra o PR, marque o checklist do template de PR e ponha a URL do PR no campo `PR`.
6. Valide: `bash scripts/check-adr.sh` (da raiz do repo).

## Aceitar (obrigatório antes do merge)

Quem faz o merge (dev ou bot de release) executa, um ADR por vez, depois da aprovação (o owner, se `Risco: alto`):

1. Atualize a branch com o destino: `git fetch` e `git merge origin/<destino>` (sem rebase nem force push).
2. `bash scripts/check-adr.sh docs/adr --proximo` → número livre, ex.: `0007`.
3. `git mv docs/adr/proposto-<slug>.md docs/adr/0007-<slug>.md`; título `# ADR-0007: ...`.
4. `Status: Aceito`, `Decidido por: <nome>` (risco alto: `Owner (<nome>)`), `PR:` com a URL. Se substitui outro ADR, ponha `Substitui: ADR-NNNN` e, no antigo, `Status: Substituído por ADR-0007` (só agora, quando o número existe). Se o antigo está em `LEGADO`, não edite o arquivo: cite o nome dele no Contexto do novo e escreva "substituído por ADR-0007" na linha dele no índice.
5. Linha no `docs/adr/README.md`: `- [0007 Título](0007-<slug>.md) — uma frase com a decisão` (índice em tabela: `| [0007 Título](0007-<slug>.md) | ... |`). O link vem primeiro na linha, um ADR por linha; se faltar, o check mostra a linha a colar.
6. `bash scripts/check-adr.sh docs/adr --estrito` precisa dar `OK` **nessa árvore atualizada**. Commit, push e merge.

Se outro ADR entrou no destino depois do passo 1, repita o aceite: o número pode ter mudado. Renomeie a partir do nome atual (`git mv docs/adr/<n-atual>-<slug>.md docs/adr/<n-novo>-<slug>.md`), atualize o título, a linha do índice e o `Status: Substituído por ADR-<n-novo>` do ADR antigo (se houver) e rode `bash scripts/check-adr.sh docs/adr --estrito` de novo.

O passo 6 reduz a chance de número repetido, mas não a elimina: dois PRs podem validar o mesmo número antes de qualquer merge. A duplicação é detectada pelo check estrito na main (CI opcional) ou pelo próximo aceite. Quando acontecer, renumere o ADR que entrou por último (arquivo, título, índice e referências).

## Reavaliar

- `bash scripts/check-adr.sh docs/adr --vencidos` lista ADRs Aceitos com reavaliação vencida.
- Preencha **Resultado**: data, a decisão se confirmou (sim/parcial/não), o que mudou, ação. Manter: nova `Data de reavaliação`. Substituir: registre a intenção no Resultado; o ADR antigo só passa a `Status: Substituído por ADR-NNNN` no aceite do novo, quando o número existe. Descontinuar: `Status: Descontinuado`.
- Fora isso, ADR Aceito não se edita.

## Status

`Proposto` · `Aceito` · `Substituído por ADR-NNNN` · `Descontinuado` · `Rejeitado`

## ADRs antigos fora do padrão

Não renumere. Liste os arquivos antigos em `docs/adr/LEGADO` (um nome por linha) e garanta que todos estão no índice, uma linha por arquivo (`- [título](arquivo.md)`; com espaço no nome, `- [título](<arquivo antigo.md>)`).

Nome que não começa por dígitos (ex.: `adr-007.md`) precisa do número numa segunda coluna (inteiro de 1 a 9999), para contar na numeração: `adr-007.md 7`. Nome já numerado (`003-nome.md`) não leva coluna. `LEGADO` é validado antes de qualquer modo (inclusive `--proximo`): linha malformada, arquivo inexistente ou repetido, ou coluna ausente é erro, para que o próximo número não repita o do legado.

## Limites conhecidos

- No índice (`docs/adr/README.md`), só conta a linha que começa com o link: `- [texto](arquivo.md)`, `* [texto](arquivo.md)` ou `| [texto](arquivo.md) |`. O texto não leva colchete nem crase; o destino é o nome exato do arquivo, sem `./`, âncora ou título. Link em outra posição, segundo link na linha e linha recuada com tab ou quatro espaços não contam.
- Comentário HTML e cerca de código (linha que começa com três ou mais crases ou tis) no índice são erro em todos os modos: tire-os do índice.
- O check lê a linha, não o Markdown renderizado: uma linha no formato conta mesmo dentro de um bloco HTML, como `<pre>`.
- `não se aplica:` exige um motivo com ao menos três letras (`não se aplica: UI` reprova; `não se aplica: só UI` passa).
- Legados diferentes podem repetir número (histórico); cite-os pelo nome do arquivo. O mesmo arquivo repetido em `LEGADO`, coluna fora de 1 a 9999 ou coluna em nome já numerado são erro.
- Seção (`## Contexto` e as demais) preenchida só com comentário HTML passa no check: confira na revisão do PR.
- `Substitui` e `Substituído por` com número repetido no legado passam sem dizer qual dos arquivos é; cite o nome do arquivo no texto do ADR novo.
- O hook opcional de pre-push valida a árvore em checkout, não a referência enviada: em `git push origin outra-branch:main`, faça antes o checkout de `outra-branch` e rode `check-adr.sh --estrito`.
- Dois PRs podem validar o mesmo número antes do merge; o check estrito na main (CI opcional) ou o próximo aceite acusa. Correção: renumerar o ADR que entrou por último.

