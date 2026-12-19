# project-ledger — fluxo `init`

Carregado sob demanda pelo `SKILL.md` apenas no `init`.

**Objetivo:** o usuário termina com achados concretos que não tinha, não só a lista de pastas.
**Orçamento:** ≤ 8 leituras baratas, sem mergulho em `src/**`, sem sub-agentes, < 10K tokens.

## Passos

1. Confirme que o cwd é um repositório git; se não for, pergunte antes de agir.
2. Crie `docs/adr/` e `docs/adr/README.md` (só cabeçalho e a lista do índice, sem comentário HTML: o check reprova; o passo a passo fica em `_como-adicionar.md`) se faltarem. **Instale no repo consumidor** (confirme com o usuário; não sobrescreva o que existir): `scripts/check-adr.sh` (chmod +x), `docs/adr/_como-adicionar.md` (de `templates/como-adicionar.md`), `docs/adr/_modelo.md` (de `templates/adr.md`) e o trecho de `templates/pr-checklist.md` acrescentado a `.github/pull_request_template.md` (crie se faltar). Ofereça, como opcionais, `templates/pre-push-adr.sh` → `scripts/pre-push-adr.sh`, chamado por um hook em `$(git rev-parse --git-path hooks)/pre-push` **somente se não existir nenhum pre-push** (se existir, não instale nem componhe: informe que o controle obrigatório é o protocolo de aceite com `check-adr.sh --estrito` na árvore final, e que o time pode chamar `scripts/pre-push-adr.sh` pelo gerenciador de hooks que usa; veja `README.md` da skill) e `templates/ci-check-adr.yml` → `.github/workflows/check-adr.yml` (só com Actions). Todos os caminhos citados nesses arquivos valem no repo consumidor. Rascunhos locais (`.claude/tasks/`) só se ele pedir; nesse caso garanta `.claude/` no `.gitignore`.
3. **Varredura de superfície** (teto de 8 leituras rasas):
   - manifesto: `package.json` / `pyproject.toml` / `go.mod` / `Cargo.toml` (o primeiro que existir);
   - `README.md` (as ~100 primeiras linhas) e `.gitignore`;
   - `ls` do topo e `ls` de um nível de `src/`, `app/` ou `lib/`;
   - `ls .github/workflows/` (ou `.circleci/`, `.gitlab-ci.yml`);
   - config da stack só se óbvia: `astro.config.*`, `next.config.*`, `vite.config.*`, `tsconfig.json` (só `strict`).
4. **Smell tests** sobre o que já foi lido, sem novas leituras (tabela abaixo).
5. Se já existir ADR (de qualquer numeração), **não gere baseline**: ofereça `adr migrate` e proponha um ADR para o que mudou. Senão, gere `docs/adr/proposto-baseline.md` de `templates/adr-0001-baseline.md`, preenchendo com honestidade. Peça a URL da task do ClickUp; ele recebe o número `0001` no aceite.
6. Não crie tasks de acompanhamento: liste como **sugestões** na saída.
7. Não faça commit.

## Saída

```
project-ledger iniciado

Criado:
• docs/adr/proposto-baseline.md   (vira 0001 no aceite)
• docs/adr/README.md
• scripts/check-adr.sh, docs/adr/_como-adicionar.md, _modelo.md, checklist no template de PR
• hook/CI opcionais              (ou "não solicitado")

N achados:
• [decisão implícita] {regra curta} — propor ADR?
• [lacuna]            {o que falta} — task sugerida: {slug}
• [oportunidade]      {o que dá para ligar barato}

Próximos passos:
1. Revisar o baseline (~2 min)
2. Decidir quais decisões implícitas ratificar (`adr new <slug>`)
3. Abrir tasks no ClickUp para as lacunas relevantes (/criar-task)
```

## Smell tests

| Teste | Sinal | Tag |
|---|---|---|
| Vários lockfiles | 2+ entre `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `bun.lockb` | `[lacuna]` padronizar gerenciador de pacotes |
| Sem CI | `.github/workflows/` ausente ou vazio (e sem `.circleci/`, `.gitlab-ci.yml`) | `[lacuna]` CI inexistente |
| Runner sem script | dep de `vitest`/`jest`/`mocha`/`pytest`/`playwright` sem script `test` | `[oportunidade]` ligar os testes |
| Env sem doc | dep que carrega `.env` e sem `.env.example` | `[lacuna]` documentar variáveis (só verifique a existência do `.env.example`; nunca leia `.env`) |
| Sem linter | sem `eslint`/`biome`/`ruff`/`golangci-lint` e sem script `lint` | `[oportunidade]` adicionar linter |
| TS sem strict | `tsconfig.json` com `strict` falso ou ausente | `[oportunidade]` apertar o tsconfig |
| SSR com adapter | Astro/Next com `output: 'server'`/`'standalone'` + adapter | `[decisão implícita]` deploy preso ao adapter |
| ORM nas deps | `drizzle-orm`/`prisma`/`typeorm`/`mongoose` | `[decisão implícita]` persistência via {{orm}} |
| SDK de LLM | `@anthropic-ai/sdk`/`openai`/`@langchain/*`/`@google/genai` | `[decisão implícita]` estratégia de LLM |
| Multi-idioma | `src/locales/` ou `src/i18n/` com 2+ arquivos | `[decisão implícita]` setup de idiomas |

Se um teste exigir nova leitura, pule: o orçamento vale mais que a completude.

## Anti-inchaço

- Não leia nada em `src/**` além do `ls` de um nível.
- Não infira arquitetura de módulos pelos nomes de arquivo: fica para uma task futura.
- Abra no máximo 2 arquivos de config; pare no mais relevante para a stack.
