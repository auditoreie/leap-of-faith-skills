# chrono — referência técnica

Leia só ao depurar discrepância, montar `--mapa`/`--scrub`/`--ids-clickup` ou investigar sessão faltante.

## Onde cada agente guarda o histórico

| Agente | Histórico | Horário do evento |
|---|---|---|
| `claude` | `~/.claude/projects/<pasta>/<sessão>.jsonl` (+ `subagents/`) e perfis do Orca | `timestamp` na raiz de cada evento `user`/`assistant` |
| `codex` | `~/.codex/sessions/AAAA/MM/DD/rollout-*-<uuid>.jsonl` (+ `codex-runtime-home` do Orca, se existir) | `timestamp` na raiz; cwd em `session_meta` |
| `grok` | `~/.grok/sessions/<cwd codificado>/<sessão>/updates.jsonl` + `prompt_history.jsonl` | `timestamp_us`; prompts com `timestamp`/`session_id`; cwd em `summary.json` |
| `gemini` | `~/.gemini/antigravity-cli/conversations/<id>.db` (SQLite, tabela `steps`) + `conversation_summaries.db`; `agy-sessions/*/conversations` do Orca | `steps.metadata` (protobuf, campo 1 = Timestamp); `step_type` 14 = mensagem do usuário |

O diretório do Orca varia por sistema (macOS `~/Library/Application Support/orca`; Linux `$XDG_CONFIG_HOME/orca`; Windows `%APPDATA%\orca`). Pasta de histórico em outro lugar: `--raiz`, `--raiz-codex`, `--raiz-grok`, `--raiz-gemini` (quando alguma é passada, só as passadas são lidas).

## O que conta como tempo

- Claude: eventos `user`/`assistant` (fora mensagens do Orca/sistema); Codex: itens do modelo e marcos de turno, sem `token_count` nem injeção de contexto; Grok: chamadas, pensamento, mensagens e fim de turno, sem `hook_execution`; Gemini: steps com horário.
- A ordem de serviço do worker conta (é o início real). Pausa maior que `--corte-min` (10) quebra o intervalo; duração = último evento − primeiro.
- Sessão de chat/direta só vira execução de agente no bloco que tem ao menos um evento do agente; só digitação do dono vai para o tempo do dono.
- A primeira mensagem da sessão é lida mesmo antes de `--inicio`, para a sessão que cruza a janela manter tipo e task.

## Ligação a task e empresa

- Worker: ID no título da ordem (linha após `=== TASK ===`) → item do quadro via `--mapa` → ID único/dominante na ordem e na conversa. Chat e sessão direta: ID citado no intervalo.
- Empresa: prefixo da task → pasta do repositório → bot do chat → palavra-chave (marcada como inferida).
- Sem task, IDs dispersos ou ID bruto sem mapeamento (`cu:`) → **pendência**, nunca lançamento.

## Arquivos de entrada

- `--lancamentos` / `--lancamentos-dono`: JSON `[{task, start, end|duration, empresa?}]` (ou `{data|time_entries|entries: [...]}`). `start`/`end`: epoch em ms ou ISO; `duration` **sempre em ms** (como na API). Sem `empresa` e sem ID que a revele, desconta de todas as empresas.
- `--mapa`: CSV com `id_sessao,item,task,descricao` (`tipo` opcional; só `worker` ou vazio). `id_sessao`: `claude:` + 8 primeiros hex; `codex:`/`grok:`/`gemini:` + 8 últimos. Vários `--mapa`: o primeiro que cita a sessão vale. A descrição passa pelo scrub.
- `--ids-clickup`: JSON `{id bruto: custom id}`. `--scrub`: JSON `{regex: substituição}` para nomes de pessoas/clientes (fora do repo).
- Outras flags: `--lancamentos-dono`, `--nota` (texto no topo do `.md`), `--fuso`, `--minimo-seg` (60), `--sessoes ID[,ID]` (filtra só a saída: o recorte usa todas as sessões da empresa), `--agentes` (parcial gera aviso: sobreposição com os demais não verificada).

## Saídas

`proposta-lancamentos.json` (`lancamentos`, `tempo_dono`, `pendencias`, `ja_lancado_removido`, `abaixo_do_minimo`, `sem_empresa`, `avisos`), `.md`, `.csv`, `sessoes.csv`, `pendencias.csv`, `tempo-dono.csv`. Todas têm a coluna `agente` (`claude+codex` quando o trecho junta sessões).

## Limites

- Gemini = Antigravity CLI (`agy`). O Gemini CLI clássico (`~/.gemini/tmp/<hash>/chats`) não é lido (formato nunca verificado).
- Antigravity: horário vem de protobuf sem esquema oficial (campo 1 e `step_type` 14 confirmados por inspeção). Conversa em escrita pode vir incompleta; step sem horário não conta.
- Grok sem `prompt_history.jsonl` perde a ordem de serviço e fica sem task.
- Mensagem do dono dentro de worker não é contada. Desconto de lançamento existente é por intervalo e empresa, não por task.
- Nomes de pessoas/clientes nas descrições dependem de `--scrub` e da leitura final.
