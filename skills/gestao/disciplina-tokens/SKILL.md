---
name: disciplina-tokens
description: Ensina supervisor, bots e workers a gastar menos tokens sem perder qualidade — corta o chat antes da compactação, manda aviso e agendamento para conversa curta, e só acorda automação quando um script de precheck acha algo a dizer. Use quando o usuário disser "disciplina de tokens", "gastar menos tokens", "contexto estourou", "contexto passou de 150k", "medição de tokens", "precheck de automação", "/disciplina-tokens", "split the chat", "token discipline", "context is too big". NÃO use para escolher o modelo de um subagente (isso é /despachar-dev), para orquestrar uma tarefa grande (isso é /desmond), para trocar de conta quando a cota acaba (isso é /revezar-agentes) nem para encurtar o estilo do texto.
---

# disciplina-tokens

Corta releitura. Completa `/despachar-dev` e `/desmond`.

**Argumento:** `$ARGUMENTS` — vazio aplica as regras ao chat atual; `medir` só liga a medição; `cortar <assunto>` grava a retomada e encerra o assunto neste chat.

## Fronteira

| Pedido | Onde |
|---|---|
| Modelo do subagente, ficha `[C·R]`, custo do despacho | `/despachar-dev` |
| Mapa, despacho e síntese de uma tarefa grande | `/desmond` |
| Cota acabou, trocar de conta ou de agente | `/revezar-agentes` |
| Quando cortar o chat, onde cair aviso, precheck, medição | esta skill |

Decisão do owner em 16/12/2026: não trocar o modelo padrão dos bots agora.

## Fundamento

Medido em 16/12/2026, 7 dias, nos históricos locais dos bots:

- Cerca de 99% dos tokens são releitura (cache). A saída é cerca de 1%. Encurtar o texto rende pouco: em 86 tarefas, a JetBrains mediu cerca de 8,5% a menos de saída (https://blog.jetbrains.com/ai/2026/07/speak-to-ai-agents-like-cavemen-tosave-tokens/). O projeto caveman admite de 1 a 1,5 mil tokens a mais de entrada por turno (https://raw.githubusercontent.com/JuliusBrussee/caveman/main/docs/HONEST-NUMBERS.md).
- Cada ferramenta reenvia a conversa inteira. Contexto típico: 150 mil a 310 mil. O maior volume relido na semana foi 1,7 bilhão. A compactação automática só entra perto do teto da janela, então não economiza.
- Leitura de cache custa 10% do preço na API (https://docs.claude.com/en/docs/build-with-claude/prompt-caching) e conta no limite de uso.
- Chat novo já nasce com 76 mil a 90 mil tokens. Abrir cedo paga essa base de novo; esperar a compactação rele o chat grande a cada ferramenta.

## Regras

1. **Um chat, um assunto, vários problemas.** Quando a soma de `input_tokens`, `cache_read_input_tokens` e `cache_creation_input_tokens` da última resposta passar de 150 mil — e no máximo aos 200 mil — grave a retomada e siga em chat novo. Não espere a compactação. A página leva objetivo, decisões, próximo passo e o que não refazer.
2. **Aviso, relato de worker e agendamento ficam em chat curto**, fora do principal. No Orca a automação usa `--runs-in new`. Mensagem a outro bot só quando pede ação; junte os assuntos numa mensagem.
3. **Agendamento só com precheck.** O script olha. Exit 0 acorda o agente; qualquer outro código pula. O agente não varre histórico.
4. **Modelo pelo tamanho da tarefa:** `/despachar-dev`. Sem modelo padrão de bot.
5. **MCPs, leitura curta.** No ClickUp, `/desmond` já pede `detail_level: "summary"` na rastreabilidade. Em qualquer MCP, o mesmo: summary e filtro (`list_ids`, `statuses`, `tags`). Sem payload completo quando status, id ou nome bastam.
6. **Medição semanal:** `scripts/medir-tokens-bots.py`. Argumentos e códigos de saída estão no cabeçalho; leia-o só no modo `medir`.

## Token discipline

- Não abra `/despachar-dev` nem `/desmond` para aplicar estas regras: a fronteira basta.
- Retomada curta. Sem transcrição, diff ou lista de ferramentas.
- Quem lê JSONL de uso é o script, não o modelo.

## Safe-mode

- Sem pedido (`cortar`, `medir`, ou aplicar a disciplina neste chat), não grave página, não crie automação e não encerre assunto.
- `memory_write_page` substitui a página. Path novo: `notes/estado-<assunto>-<AAAA-MM-DD>.md`.
- Não apague histórico, não troque modelo de bot, não faça push nem merge.

## Fallback

- ai-memory fora: grave `estado-<assunto>-<data>.md` no diretório de trabalho e marque "página não gravada".
- Pasta ou prefixo ausente: o script sai 2 e a automação não acorda. Mostre o erro. Não invente caminho.

## Passos

1. **Tamanho.** Some os três campos de entrada da última resposta. Abaixo de 150 mil, sem `cortar`: aplique as regras 2 a 5 ao pedido e pare.
2. **Cortar.** Aos 150 mil, ou com `cortar`: quatro seções e `memory_write_page`. Corpo começa com `# Estado: <assunto>`. Cliente estático passa `workspace` e `project` juntos (nomes no `.ai-memory.toml`, senão o remote normalizado). Não passe `title`.
3. **Chat novo.** Informe o caminho da página e pare o assunto. Não recole o histórico.
4. **Aviso ou agendamento.** Conversa nova (`--runs-in new`). Sem mensagem a outro bot se ninguém precisa agir.
5. **Medir.** Seção Medição. Não varra histórico no modelo.

## Medição

Depois do `install.sh`, o script fica em `~/.claude/skills/disciplina-tokens/scripts/medir-tokens-bots.py`. Teste antes de agendar (`--print` mostra o relatório; exit 0 é "tem o que dizer"):

```bash
TOKENS_PREFIXO='<prefixo-dos-bots>' \
  python3 -I ~/.claude/skills/disciplina-tokens/scripts/medir-tokens-bots.py --print
```

`<prefixo-dos-bots>` é o início do nome das pastas em `~/.claude/projects`. Não é caminho de pessoa.

Precheck semanal, segunda às 09:00 (`--day 1`, domingo é 0). `automations run` ignora o precheck de propósito. No Linux, fora de um terminal do Orca, use o executável da sessão (`ORCA_CLI_COMMAND`), não um `orca` genérico:

```bash
orca automations create --bot <bot> --name "Medição de tokens" \
  --trigger weekly --day 1 --time 09:00 --runs-in new \
  --precheck "TOKENS_PREFIXO='<prefixo-dos-bots>' python3 -I ~/.claude/skills/disciplina-tokens/scripts/medir-tokens-bots.py" \
  --prompt "Leia ~/.orca/state/tokens-bots-ultimo.txt e relate só quem passou do teto. Não meça de novo."
```

Relatório em `TOKENS_ESTADO` (padrão `~/.orca/state`): `tokens-bots-ultimo.txt` e `tokens-bots.log`.

## Output

```
disciplina-tokens
- Contexto: <N mil> → manter | cortar
- Retomada: <caminho> | não pedida | local, página não gravada
- Fora deste chat: <aviso, agendamento ou nada>
- Medição: <exit e quem passou> | não rodou
```
