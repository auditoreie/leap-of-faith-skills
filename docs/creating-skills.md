# Criando e documentando uma skill

Guia normativo do repositório. Vale tanto pra quem escreve à mão quanto pra quem pede a um agente
("crie uma skill que…") — nesse caso, **aponte este arquivo pro agente** e exija que ele siga a
estrutura daqui.

## O que é uma skill

Uma pasta com um `SKILL.md`. O Claude Code lê o **frontmatter** de todas as skills instaladas no
início da sessão, e carrega o **corpo** só quando decide invocar aquela skill. Isso define a regra
que governa todo o resto:

> O frontmatter é o que sempre custa tokens. O corpo custa quando a skill roda. O detalhe em arquivo
> separado só custa quando o corpo mandar ler.

Escrever uma boa skill é, essencialmente, distribuir a informação entre essas três camadas.

## Quando criar

Crie quando o padrão **se repete em mais de um projeto**. Não crie pra:

| Situação | Onde vive |
|---|---|
| Regra de um repositório só | `CLAUDE.md` daquele repo |
| Comando de build/dev de um repo | `.claude/skills/` do próprio repo |
| Preferência pessoal de estilo | `~/.claude/CLAUDE.md` |
| Coisa que já existe como skill aqui | Estenda a existente, não duplique |

## Onde colocar

Skills são agrupadas **por tema**, e o tema é a área em que a skill atua:

```
skills/
├── engenharia/     ← como o agente trabalha: orquestração, revisão, qualidade, gate de contribuição
├── gestao/         ← fluxo de trabalho: tasks, decisões, tempo, rastreabilidade
└── integracoes/    ← conhecimento de plataformas externas: APIs, SDKs, protocolos
```

Tema novo é permitido — crie a pasta e justifique no PR. O `install.sh` recursa em
`skills/**/SKILL.md` em qualquer profundidade, e o nome instalado é o **basename da pasta da skill**
(`skills/gestao/release/` instala como `/release`). Nomes precisam ser únicos no repo.

**Nome da skill:** uma palavra, minúscula, sem hífen nem acento, a que a pessoa diria ao pedir. Ação
vira ordem (`forja`, `testa`); produto ou documento leva o nome dele (`coolify`, `adr`); skill de
terceiro mantém o original (`frontend-design`). Não pode repetir comando nem apelido nativo do Claude
Code ou do Grok, porque a skill cobriria o comando ou ficaria escondida por ele: a `/valida` bloqueia
pelo arquivo `skills/engenharia/valida/scripts/comandos-nativos.txt`.

## Anatomia da SKILL.md

```markdown
---
name: nome
description: Use <situação>. O que faz. Gatilhos literais. NÃO use para <vizinha> (isso é /<skill>).
---

# nome

Uma ou duas frases: o que a skill resolve e qual é a fronteira dela.

**Alvo/argumento:** `$ARGUMENTS` — o que se espera receber, com exemplo.

## Token discipline
O que ler, o que não ler, o que é lazy-load.

## Safe-mode
O que a skill nunca faz sozinha.

## Fallback
O que faz quando falta pré-requisito (auth, binário, MCP, config): informa, pede autorização, segue parcial.

## Passos
Numerados, na ordem, com o comando concreto de cada um.

## Output
O formato exato do resumo final.
```

### O campo `description` é o mais importante do arquivo

É o que o Claude vê antes de decidir invocar a skill, e ele pode ver **só o começo**: a lista de
skills tem um orçamento de 1% da janela de contexto e, quando estoura, o Claude Code corta a
descrição das menos usadas
([doc](https://code.claude.com/docs/en/skills.md#skill-descriptions-are-cut-short)). Uma descrição que
começa pelo que a skill faz chega cortada antes de dizer quando usá-la. O formato:

```
Use <quando|para|antes de|ao> <situação>. <O que faz, em uma frase>. <Gatilhos literais que importam>. NÃO use para <vizinha que de fato confunde> (isso é /<skill>).
```

- **Uma linha só**, não vazia, sem aspas em volta, sem bloco (`>` ou `|`), sem `: ` e sem ` #`,
  porque assim o texto é o próprio valor em YAML e o scanner não precisa interpretá-lo.
- Os **primeiros 60 caracteres dizem a situação**: é o que sobrevive ao corte.
- **Até 400 caracteres** no total, somando `when_to_use` se houver (acento conta 1).
- **Gatilhos literais** são as frases que o usuário digita. Os que não couberem vão pro corpo.
- **Fronteira negativa** só com a skill vizinha que confunde de verdade.

```yaml
# ruim — não diz quando, não tem gatilho, não tem fronteira
description: Ajuda com rebase.

# bom
description: Use para rebasear ou atualizar sua branch sem perder trabalho. Cria backup ref, pede confirmação, resolve conflitos lendo os dois lados e revalida. Gatilhos "rebase", "atualiza minha branch com a dev", "resolve os conflitos do rebase". NÃO use para merge, cherry-pick nem PR de release (isso é /release).
```

A `/valida` bloqueia descrição nova ou alterada que passe de 400 caracteres, não comece com
`Use ` ou não traga `NÃO use`.

### Progressive disclosure

`SKILL.md` ≤ 150 linhas. O que passar disso vira arquivo separado, lido sob demanda:

```
skills/<tema>/<nome>/
├── SKILL.md            ← roteamento + passos + budget  (sempre lido quando a skill roda)
├── conventions.md      ← convenções e detalhes         (lido quando o SKILL.md mandar)
├── references/         ← documentação de referência    (um arquivo por assunto)
├── scripts/            ← executáveis determinísticos   (grep/curl > pedir pro modelo raciocinar)
└── templates/          ← modelos de arquivo gerado
```

No corpo, aponte explicitamente: *"Leia `references/webhooks.md` **apenas** se a tarefa envolver
verificação de assinatura."* Referência sem condição de leitura vira leitura incondicional.

**Prefira script a prosa** quando a tarefa for determinística. Um `scan.sh` com grep custa alguns
tokens e não erra; a mesma verificação descrita em prosa custa uma leitura inteira e depende do
modelo não se distrair.

Script de skill **não interpreta YAML nem Markdown livre com `sed` ou `awk`**: restrinja o formato
aceito ou use um parser da biblioteca padrão.

## Princípios obrigatórios

1. **Token discipline explícita** — toda skill declara o que ler, o que evitar e o que é lazy-load.
2. **Safe-mode explícito** — toda skill declara o que nunca faz sem confirmação. Skill não faz git,
   não deleta arquivo, não chama API externa sem comando do usuário.
3. **Sem segredo, sem dado de cliente** — placeholders sempre (`provider-1`, `PROJ-25`,
   `<workspace>`). Credencial se lê de config local, nunca do corpo da skill. A `valida` só barra nome
   de cliente que esteja na lista local `~/.config/valida/nomes.txt`, e sem ela avisa que não conferiu
   ([como criar](../CONTRIBUTING.md#lista-de-nomes-de-cliente)).
4. **Roteamento por intent** — se a skill tem várias operações, decida por `$ARGUMENTS` logo no topo.
5. **Output com valor percebido** — a operação principal termina com um resumo curto: o que mudou e
   o que vale fazer em seguida.
6. **Fronteira declarada** — diga de qual skill vizinha você se diferencia, nos dois sentidos.
7. **Fallback explícito** — pré-requisito ausente não encerra a skill: ela diz o que faltou e como resolver, pede
   autorização e prossegue com o que dá, marcando no output o que ficou sem verificar. Nunca para em silêncio;
   nunca transforma "não verificado" em "ok".

## Como documentar bem (a parte que os agentes erram)

- **Escreva o comando, não a intenção.** "Busque o Project ID" é instrução vaga; o bloco `curl` com
  o `python3 -c` que extrai o campo é executável.
- **Diga o que fazer quando der errado.** Todo passo que pode retornar vazio precisa da linha "se
  vier vazio, pare e mostre X — não chute".
- **Documente a pegadinha junto do passo.** O aviso de que o webhook do Coolify é POST-only vale mais
  ao lado do comando do que numa seção "Notas" no fim.
- **Use tabela pra decisão, lista pra sequência.** Se o leitor precisa escolher, tabela; se precisa
  executar em ordem, lista numerada.
- **Mostre o output esperado.** Um bloco com o formato exato do resumo final elimina variação entre
  execuções.
- **Não repita o que o Claude já sabe.** Documentar sintaxe de bash ou o que é um commit é gasto de
  token sem retorno. Documente o que é específico: o endpoint, o campo obrigatório, a ordem.
- **Uma skill, uma responsabilidade.** Se a descrição precisa de "e também", provavelmente são duas.

## Processo

1. Leia este guia e escreva `skills/<tema>/<nome>/SKILL.md`.
2. Instale e teste de verdade: `./install.sh`, abra um projeto, invoque a skill algumas vezes.
3. Itere com base no uso real — principalmente na `description`, que só se calibra vendo a skill
   disparar (ou não) nas situações certas.
4. **Rode o gate antes do PR:** `/valida` (ou `./skills/engenharia/valida/scripts/scan.sh`).
5. Confira o texto do PR (`scan.sh --texto corpo.md`), abra o PR e rode `scan.sh --pr <N>`. Veja
   [CONTRIBUTING.md](../CONTRIBUTING.md) pro fluxo de fork e review.

## Antipadrões

- Skill que delega tudo a subagentes — custa muito mais do que resolve.
- Skill que carrega o repositório inteiro "pra entender o contexto".
- Skill que toma ação destrutiva sem confirmação.
- `SKILL.md` > 200 linhas sem lazy-load.
- Skill que duplica outra existente em vez de estendê-la.
- `description` genérica — a skill fica instalada e nunca é invocada.
- Credencial, ID real de cliente ou path absoluto de máquina no corpo.

## Versionamento

Mudança de comportamento vira commit explícito, em conventional commits, uma linha:

```
feat(skill/nome): ...
fix(skill/nome): ...
docs(skill/nome): ...
```
