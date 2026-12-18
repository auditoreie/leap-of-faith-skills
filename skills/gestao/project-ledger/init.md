# project-ledger — fluxo `init`

Carregado sob demanda pelo `SKILL.md` apenas no `init`.

**Objetivo:** o usuário termina com achados concretos que não tinha, não só a lista de pastas.
**Orçamento:** ≤ 8 leituras baratas, sem mergulho em `src/**`, sem sub-agentes, < 10K tokens.

## Passos

1. Confirme que o cwd é um repositório git; se não for, pergunte antes de agir.
2. Crie `docs/adr/` e `docs/adr/README.md` (só cabeçalho e a seção "Como adicionar um ADR") se faltarem. Copie `scripts/check-adr.sh` da skill para `scripts/` do repo e `templates/ci-check-adr.yml` para `.github/workflows/check-adr.yml` **apenas se o usuário aceitar**. Rascunhos locais (`.claude/tasks/`) só se ele pedir; nesse caso garanta `.claude/` no `.gitignore`.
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
• scripts/check-adr.sh + CI       (ou "não solicitado")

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
