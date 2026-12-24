# HOWTO — usando as skills

## Instalação (uma vez por máquina)

```bash
git clone git@github.com:auditoreie/leap-of-faith-skills.git ~/leap-of-faith-skills
~/leap-of-faith-skills/install.sh
```

O script:
- cria `~/.claude/skills/` se não existir;
- recursa em `skills/**/SKILL.md`, em qualquer profundidade;
- cria um symlink por skill, nomeado pelo **basename da pasta** da skill;
- não sobrescreve symlink divergente nem cópia local sem confirmação.

Atualizar depois é `git pull` em `~/leap-of-faith-skills/`: como são symlinks, o pull já vale pra
todos os projetos. Quando o pull **adiciona, remove ou renomeia** skill, rode `install.sh` de novo:
ele cria os links novos e oferece remover os que ficaram quebrados.

## Como o Claude Code descobre as skills

Skills vivem em `~/.claude/skills/<nome>/SKILL.md`. O Claude lê o **frontmatter** (`name`,
`description`) de todas no início da sessão e carrega o corpo só quando invoca aquela skill. Por isso
a skill dispara de dois jeitos:

- **por comando** — você digita `/nome`;
- **por intent** — o que você pediu casou com a `description`.

O agrupamento por tema (`skills/engenharia/…`) é organização do repositório e não aparece no nome
instalado.

## Skills disponíveis

### engenharia

#### `desmond`

Modo de orquestração com **acionamento explícito** (`/desmond`). Planeja antes de agir, despacha cada
trabalho pro agente mais barato que dá conta e reserva o modelo de fronteira pra síntese e decisão.

**Quando usar:**
- Tarefa grande ou multi-arquivo, com o mínimo de tokens e o máximo de qualidade —
  `/desmond <tarefa>`, ou `/desmond` sozinho aplica à tarefa em curso
- Decidir **onde** cada trabalho roda: inline → subagente único → fan-out → `Workflow` (escada de
  custo crescente; `Workflow` só com opt-in seu)
- Trocar repetição manual por um loop agendado, quando isso sair mais barato que fazer na mão

**Não** dispara sozinha, não compensa em tarefa trivial de um passo e não escala pra `Workflow` sem
você pedir.

#### `/valida`

Gate de contribuição — rode **antes de todo PR** neste repositório.

```bash
/valida                          # audita o diff contra a main
/valida skills/gestao/nova # audita uma skill específica

# ou direto, sem o agente:
./skills/engenharia/valida/scripts/scan.sh
```

Bloqueia: segredo e credencial, `.env` e derivados, chave privada, PII, nome de cliente (da sua lista), binário,
arquivo > 1 MB, frontmatter inválido, nome de skill duplicado. Sinaliza como ressalva: SKILL.md longa
demais, falta de token budget ou safe-mode, padrão destrutivo, caminho absoluto de máquina.

Exit code `1` quando há bloqueio — serve direto em CI.

Nome de cliente só é barrado se estiver em `~/.config/valida/nomes.txt` (ou `VALIDA_NOMES`), um por
linha, fora do repositório; sem a lista o script avisa que não conferiu
([como criar](CONTRIBUTING.md#lista-de-nomes-de-cliente)). O texto do PR se confere com
`scan.sh --texto corpo.md` antes de publicar e `scan.sh --pr <N>` depois de aberto.

**Neste repositório o gate já é automático:** o `install.sh` aponta `core.hooksPath` pra `.githooks/`,
e o hook de `pre-commit` roda o scanner sobre os arquivos em stage a cada commit. Bloqueio aborta o
commit; ressalva passa e aparece no review. Confira com `git config core.hooksPath` — deve responder
`.githooks`.

> Se o gate acusar credencial real: **revogue a chave primeiro**. Apagar do arquivo não resolve —
> o histórico do git preserva o valor commitado.

### gestao

#### `/adr`

Orquestra **decisões de engenharia** como ADRs versionados em `docs/adr/`. A task do ClickUp é a fonte
de verdade do trabalho; o ADR linka a task e o PR. Ciclo: `Proposto` no PR → `Aceito` no merge (risco
alto: aceito pelo owner), com seção Segurança e LGPD e data de reavaliação.

- `/adr init` — bootstrap: cria `docs/adr/`, instala `scripts/check-adr.sh`, o guia manual,
  o modelo e o checklist de PR no repositório, e gera o baseline provisório
- `adr new <slug>` — registra uma decisão (arquivo provisório `proposto-<slug>.md`)
- `adr accept <slug>` — no merge: número definitivo, `Aceito`, índice e check estrito
- `adr review <n>` / `adr due` — reavaliação e lista de ADRs vencidos
- `adr check` / `adr migrate` — roda o validador / registra ADRs antigos sem renumerar
- `status` — últimos ADRs e vencidos
- `task new/update/close` e `sync clickup` — opcionais (rascunho local); não fazem parte do fluxo básico

Quem não usa Claude Code segue `skills/gestao/adr/templates/como-adicionar.md`.

Detalhe em `skills/gestao/adr/SKILL.md` (+ `conventions.md`, lazy-load).

#### Fluxo ClickUp

`/ecossistema` uma vez por cliente (grava `<raiz>/.claude/ecossistema.json`, fora deste
repositório) → `/task <demanda>` por demanda → `/release <base> <head>` na release.
`/aprende` fecha o ciclo: erro que se repetiu vira checagem. Cada skill tem o detalhe no
próprio `SKILL.md`.

### integracoes

#### `/whatsapp`

Referência da WhatsApp Business Platform (Cloud API / Graph API / WABA): templates, ciclo de vida de
números, webhooks com HMAC SHA-256, Flows com endpoint criptografado, analytics, Embedded Signup e
códigos de erro. Dispara por intent — mencione WABA, Cloud API, template rejeitado, número que não
registra, webhook que não chega.

Detalhe por assunto em `skills/integracoes/whatsapp/references/`, com scripts em `scripts/` (cliente
Graph, upload resumable, verificação de HMAC).

## Usando em um projeto novo

1. `cd ~/seu/repo`
2. `claude`
3. `/adr init`
4. Revise o `docs/adr/proposto-baseline.md` gerado (vira `0001` no aceite)
5. Siga trabalhando — `/adr new <slug>` quando houver uma decisão digna de registro

## Customização local

Pra customizar uma skill **só na sua máquina**, não edite o symlink — clone a skill:

```bash
cp -r ~/leap-of-faith-skills/skills/gestao/adr ~/.claude/skills/adr-local
rm ~/.claude/skills/adr   # remove o symlink
```

Edite `~/.claude/skills/adr-local/` à vontade. Pra voltar ao compartilhado, rode
`install.sh` de novo.

Se a customização for útil pra mais gente, melhor mandar de volta como PR do que manter um fork
local — veja [CONTRIBUTING.md](CONTRIBUTING.md).

## Quando vale escrever uma skill nova aqui

O critério: **se você teria que explicar o mesmo padrão duas vezes pro Claude em projetos diferentes,
vira skill aqui.**

Não vira skill: instrução específica de um projeto (vai no `CLAUDE.md` daquele repo, ou em
`.claude/skills/` do próprio repo) nem preferência pessoal de estilo (vai no `~/.claude/CLAUDE.md`).

Processo completo em [docs/creating-skills.md](docs/creating-skills.md); fluxo de fork e PR em
[CONTRIBUTING.md](CONTRIBUTING.md).

## Padrão alternativo: skill project-local

Algumas skills são valiosas mas **não cabem aqui** porque amarram em detalhes de um único repositório
(portas, paths, comandos, dados de seed). O lugar delas é
`<projeto>/.claude/skills/<nome>/SKILL.md` — versionado junto com o código que orquestram.

**Exemplo típico:** uma skill `start` que sobe o ambiente do projeto (Docker ou local, cross-OS, com
seed). É específica daquele repositório, mas segue a mesma disciplina das skills daqui:

- frontmatter com gatilhos de intent claros (`rodar`, `subir`, `iniciar`, `boot`, `start`);
- seções "Quando usar" e "Quando NÃO usar" — a segunda citando skills concorrentes (`/verify`,
  `/run`) pra evitar invocação errada;
- token discipline: `SKILL.md` ≤ 150 linhas, detalhe raro (ex: Windows nativo) em arquivo lazy-load;
- sem efeito colateral automático: confirma antes de um `docker compose up` pesado, falha explícito
  se o Docker não estiver disponível.

Use isso como modelo quando o projeto tiver setup não-trivial. Não precisa copiar — siga a estrutura
(frontmatter + seções + lazy-load) e adapte.

**Como decidir entre aqui e project-local:**

| Sinal | Vai onde |
|---|---|
| Funciona em 2+ repositórios sem mudar comando/path/porta | `leap-of-faith-skills/skills/` |
| Hardcoda algo do repositório (porta, tenant, endpoint, script do monorepo) | `<repo>/.claude/skills/` |
| Orquestra fluxo cross-project (ADRs com task do ClickUp) | `leap-of-faith-skills/skills/` |
| Mistura regra geral com detalhe do repositório | Skill genérica aqui + skill fina no repo que a chama |
