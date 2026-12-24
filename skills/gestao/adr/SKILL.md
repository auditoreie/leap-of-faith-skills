---
name: adr
description: Use para registrar, aceitar ou reavaliar decisão técnica como ADR no git. Cobra task do ClickUp, seção Segurança e LGPD, autoria e data de reavaliação, e valida numeração e campos no CI. Gatilhos "registra como ADR", "registrar decisão", "novo ADR", "aceitar ADR", "ADRs vencidos", "migrar ADRs". NÃO use para ADR de hotel (diária média), edição sem decisão nem criar task no ClickUp (isso é /task).
---

# adr

Livro de decisões do repositório: **ADRs** em `docs/adr/`, versionados, com história estável. A task do ClickUp é a fonte de verdade do trabalho; o ADR linka a task e o PR. Rascunhos locais em `.claude/tasks/` são opcionais e nunca substituem o ClickUp.

Objetivo: (a) entender o projeto lendo ADRs; (b) implementar sem contrariar decisões anteriores.

**Também aciona com:** "abrir task local", "reavaliar ADR", "bootstrap do ledger", "status das decisões", `/adr init`. **Não é para:** edição de código que não representa decisão.

## Subcomandos

Roteie pela intenção ou pelo primeiro argumento. **Faça só o que foi pedido.** Argumento ambíguo: uma pergunta curta antes de agir.

| Subcomando | Quando |
|---|---|
| `init` | Primeira vez no repo, ou pedido de bootstrap. |
| `adr new <slug>` | Registrar uma decisão. Nasce `Proposto`, arquivo provisório. |
| `adr accept <slug>` | Aprovado e prestes a mergear: dá o número definitivo e passa a `Aceito`. |
| `adr review <n>` | Reavaliação: registra o Resultado e a nova data. |
| `adr due` | Lista ADRs Aceitos com reavaliação vencida. |
| `adr list` / `status` | Navegar (padrão se a intenção for incerta): últimos 3 do índice + vencidos. |
| `adr check` | Roda `scripts/check-adr.sh` e resume os erros. |
| `adr migrate` | Repo com numeração fora do padrão: registra o legado sem renumerar. |
| `task new/update/close/list` | **Opcional**: rascunho pessoal local. Veja "Rascunho local". |
| `sync clickup` | **Opcional**, fora do fluxo básico: espelha rascunhos locais, só se o MCP do ClickUp estiver autenticado. |

## Contrato de arquivos

```
<repo>/
├── docs/adr/                    ← VERSIONADO
│   ├── README.md                ← índice (linha só para ADR com número definitivo)
│   ├── LEGADO                   ← (opcional) ADRs fora do padrão, isentos de campos
│   ├── _como-adicionar.md       ← guia manual (sem IA); `_modelo.md` = template (`_*` o check ignora)
│   ├── NNNN-<slug>.md           ← definitivo (4 dígitos, próximo livre, nunca reutilizado)
│   └── proposto-<slug>.md       ← provisório, só enquanto o PR está aberto
├── scripts/check-adr.sh         ← cópia do script desta skill (hook de pre-push e CI opcional)
└── .claude/tasks/               ← opcional, local, no .gitignore
```

## Token discipline (disciplina de tokens, crítico)

- **Nunca carregue todos os ADRs.** Use o índice e escolha por título (máx. 3).
- Não carregue rascunhos fechados nem delegue a sub-agentes: leitura/escrita direta é mais barata.
- Para checar, **rode o script** em vez de reler os ADRs.
- Lazy-load: `init.md` só no `init`; `conventions.md` só em `adr migrate`, dúvida de regra ou antes de violar convenção; `templates/` só ao criar o artefato correspondente.
- `status`/`list`: `ls` + cabeçalho do índice; não abra corpo de ADR sem pedido.

## `adr new <slug>`

1. Slug: minúsculo, hífen, ≤ 40 caracteres, verbo no infinitivo (`migrar-auth-provider`).
2. Peça a **URL da task do ClickUp**. Sem task, sugira `/task`; não invente URL.
3. Leia o índice e até 3 ADRs relacionados (restrições, `[[ADR-XXXX]]`).
4. Crie `docs/adr/proposto-<slug>.md` de `templates/adr.md`: título `# ADR-????: ...`, `Status: Proposto`, `Substitui: nenhum` (opcional; ausente = nenhum; ou `ADR-NNNN`), `Decidido por: pendente`, `PR: pendente`, `Proposto por` = quem pediu, `Data de reavaliação` (sugira +6 meses; pergunte se a decisão for volátil).
5. **Risco alto** (dinheiro, autenticação, credencial, dados de vários clientes, schema ou migração, dependência nova de produção): `Risco: alto`; quem aceita é o owner.
6. Preencha **Segurança e LGPD** item a item, a partir do contexto. Sem dado: pergunte. Não se aplica: escreva `não se aplica: <motivo>`; nunca deixe em branco.
7. Rode `scripts/check-adr.sh`, informe o caminho e o próximo passo (abrir o PR com o link do ADR). Se usar ADR sem rascunho, parta do contexto da conversa.

## `adr accept <slug>`

Protocolo obrigatório, independente de CI: quem mergeia (dev ou bot de release) faz o aceite **um ADR por vez**, depois da aprovação no PR (o owner, se `Risco: alto`).

1. Atualize a branch com o destino: `git fetch` e, com a autorização do usuário, `git merge origin/<destino>` (cria um commit de merge se as duas divergiram; peça antes de rodar; sem rebase nem force push).
2. `n=$(scripts/check-adr.sh docs/adr --proximo)`: próximo número livre, contando o legado.
3. `git mv docs/adr/proposto-<slug>.md docs/adr/<n>-<slug>.md`, título `# ADR-<n>:`.
4. `Status: Aceito`; `Decidido por: <aprovador>` (risco alto: `Owner (<nome>)`); `PR` com a URL real. Se substitui outro: `Substitui: ADR-NNNN` aqui e `Status: Substituído por ADR-<n>` no antigo. Se o antigo está em `LEGADO`, não edite o arquivo: cite o nome dele no Contexto do novo e escreva "substituído por ADR-<n>" na linha dele no índice.
5. Linha no índice, com uma frase que diga a decisão.
6. **`scripts/check-adr.sh docs/adr --estrito` na árvore atualizada** precisa dar OK antes do merge. Isso reduz a chance de número repetido, mas não a elimina: dois PRs podem validar o mesmo número antes de qualquer merge. A duplicação aparece no check estrito na main (CI opcional) ou no próximo aceite; corrija renumerando o ADR que entrou por último (arquivo, título, linha do índice e `Substituído por`/`Substitui` que o citem). Se o destino andou depois do passo 1, repita o aceite: renomeie a partir do nome atual (o número pode mudar), atualize título, linha do índice e o `Substituído por` do ADR antigo (no legado, a linha dele no índice), e rode `--estrito` de novo.
7. Fora o merge autorizado no passo 1, não faça commit sem o usuário pedir.

## `adr review <n>` e `adr due`

- `adr due`: `scripts/check-adr.sh docs/adr --vencidos` (ordenado por data); mostre arquivo e data.
- `adr review <n>`: leia só esse ADR. Pergunte: a decisão se confirmou? o que mudou (custo, incidente, escala)? ação: manter, substituir ou descontinuar. Preencha **Resultado** (data, confirmou sim/parcial/não, o que mudou, ação) e:
  - manter: nova `Data de reavaliação`;
  - substituir: o novo ADR nasce por `adr new`, com `Substitui: ADR-<este>`. O ADR antigo só passa a `Status: Substituído por ADR-NNNN` no aceite do novo, quando o número existe; até lá, registre a intenção no Resultado;
  - descontinuar: `Status: Descontinuado`.
  Esses campos e o Resultado são as **únicas edições** permitidas num ADR Aceito.

## `adr migrate`

Leia `conventions.md` (seção Migração). Resumo: não renumere nem reescreva nada; liste os arquivos existentes em `docs/adr/LEGADO` (nome sem `NNN-` leva o número na segunda coluna: `adr-007.md 7`), garanta que todos estão no índice e rode o check.

## Rascunho local (opcional)

`task new <slug>` cria `.claude/tasks/open/AAAA-MM-DD-<slug>.md` de `templates/task.md`, com a URL da task do ClickUp quando houver; `task update` acrescenta ao registro; `task close` arquiva em `closed/` e pode gerar o ADR (`adr new`) usando o rascunho como entrada. Nunca versione `.claude/`.

## Safe-mode

- **Nunca execute git** (commit, push, merge) sem pedido explícito; ADRs são escritos, não commitados. `git fetch`, `git merge <destino>` e `git mv` do `adr accept` são permitidos.
- Nunca apague arquivos; nunca edite ADR Aceito além do permitido; nunca invente URL de task ou PR.
- Nada vai ao ClickUp sem `sync clickup` explícito. Nunca escreva segredo, `.env` nem dado pessoal real num ADR.

## Fallback

- Sem `scripts/check-adr.sh` no repo: ofereça copiar da skill; sem aceite, valide os campos lendo o template.
- Sem URL de task: o ADR fica provisório e o check falha em `Task (ClickUp)` até existir link.

## Saída

Uma linha com o resultado (arquivo criado/movido, status), o resultado do check e o próximo passo. Sem recapitular o ADR.

Quem não usa Claude Code: `templates/como-adicionar.md` (instalação no `README.md` desta pasta).
