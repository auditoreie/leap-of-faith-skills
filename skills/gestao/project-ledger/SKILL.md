---
name: project-ledger
description: Registra decisões de engenharia como ADRs versionados no git (status Proposto no PR, Aceito no merge, com task do ClickUp, seção Segurança e LGPD, autoria e data de reavaliação) e valida a numeração e os campos com script de CI. Use quando o usuário disser "registrar decisão", "gerar ADR", "novo ADR", "aceitar ADR", "reavaliar ADR", "ADRs vencidos", "bootstrap do ledger", "migrar ADRs", "/project-ledger", ou pedir o status das decisões do repositório. Evite para edição de código que não representa decisão. NÃO use para criar task no ClickUp com discovery (isso é /criar-task).
---

# project-ledger

Livro de decisões do repositório: **ADRs** em `docs/adr/`, versionados, com história estável. A task do ClickUp é a fonte de verdade do trabalho; o ADR linka a task e o PR. Rascunhos locais em `.claude/tasks/` são opcionais e nunca substituem o ClickUp.

Objetivo: (a) entender o projeto lendo ADRs; (b) implementar sem contrariar decisões anteriores.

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
│   ├── NNNN-<slug>.md           ← definitivo (4 dígitos, próximo livre, nunca reutilizado)
│   └── proposto-<slug>.md       ← provisório, só enquanto o PR está aberto
├── scripts/check-adr.sh         ← cópia de scripts/check-adr.sh desta skill (CI)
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
2. Peça a **URL da task do ClickUp**. Sem task, sugira `/criar-task`; não invente URL.
3. Leia o índice e até 3 ADRs relacionados (restrições, `[[ADR-XXXX]]`).
4. Crie `docs/adr/proposto-<slug>.md` de `templates/adr.md`: título `# ADR-????: ...`, `Status: Proposto`, `Decidido por: pendente`, `PR: pendente`, `Proposto por` = quem pediu, `Data de reavaliação` (sugira +6 meses; pergunte se a decisão for volátil).
5. **Risco alto** (dinheiro, autenticação, credencial, dados de vários clientes, schema ou migração, dependência nova de produção): `Risco: alto`; quem aceita é o owner.
6. Preencha **Segurança e LGPD** item a item, a partir do contexto. Sem dado: pergunte. Não se aplica: escreva `não se aplica: <motivo>`; nunca deixe em branco.
7. Rode `scripts/check-adr.sh`, informe o caminho e o próximo passo (abrir o PR com o link do ADR). Se usar ADR sem rascunho, parta do contexto da conversa.

## `adr accept <slug>`

Só depois da aprovação no PR (o owner, se `Risco: alto`) e com a branch atualizada: `git fetch` e rebase/merge da main antes.

1. `n=$(scripts/check-adr.sh docs/adr --proximo)`: próximo número livre contando legado.
2. Renomeie `proposto-<slug>.md` para `<n>-<slug>.md` (`git mv`), título `# ADR-<n>:`.
3. `Status: Aceito`; `Decidido por: <nome do aprovador>` (risco alto: `Owner (<nome>)`); `PR` com a URL real.
4. Adicione a linha ao índice com uma frase que diga a decisão, não só o tema.
5. Rode o check com `--sem-provisorio`. Não faça commit sem o usuário pedir.
6. Se outro PR tomou o mesmo número, o CI falha com "número repetido": rebase e repita o aceite (ADR não mergeado pode renumerar).

## `adr review <n>` e `adr due`

- `adr due`: `scripts/check-adr.sh docs/adr --vencidos` (ordenado por data); mostre arquivo e data.
- `adr review <n>`: leia só esse ADR. Pergunte: a decisão se confirmou? o que mudou (custo, incidente, escala)? ação: manter, substituir ou descontinuar. Preencha **Resultado** (data, confirmou sim/parcial/não, o que mudou, ação) e:
  - manter: nova `Data de reavaliação`;
  - substituir: `Status: Substituído por ADR-NNNN` (o novo ADR nasce por `adr new`, com `Supersedes`);
  - descontinuar: `Status: Descontinuado`.
  Esses campos e o Resultado são as **únicas edições** permitidas num ADR Aceito.

## `adr migrate`

Leia `conventions.md` (seção Migração). Resumo: não renumere nem reescreva nada; liste os arquivos existentes em `docs/adr/LEGADO`, garanta que todos estão no índice e rode o check.

## Rascunho local (opcional)

`task new <slug>` cria `.claude/tasks/open/AAAA-MM-DD-<slug>.md` de `templates/task.md`, com a URL da task do ClickUp quando houver; `task update` acrescenta ao registro; `task close` arquiva em `closed/` e pode gerar o ADR (`adr new`) usando o rascunho como entrada. Nunca versione `.claude/`.

## Safe-mode

- **Nunca execute git** (commit, push, merge) sem pedido explícito; ADRs são escritos, não commitados. `git mv` e `git fetch` do `adr accept` são permitidos.
- Nunca apague arquivos; nunca edite ADR Aceito além do permitido; nunca invente URL de task ou PR.
- Nada vai ao ClickUp sem `sync clickup` explícito. Nunca escreva segredo, `.env` nem dado pessoal real num ADR.

## Fallback

- Sem `scripts/check-adr.sh` no repo: ofereça copiar da skill; sem aceite, valide os campos lendo o template.
- Sem URL de task: o ADR fica provisório e o check falha em `Task (ClickUp)` até existir link.

## Saída

Uma linha com o resultado (arquivo criado/movido, status), o resultado do check e o próximo passo. Sem recapitular o ADR.

Quem não usa Claude Code: veja `README.md` desta pasta.
