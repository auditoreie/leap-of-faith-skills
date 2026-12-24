---
name: horas
description: Use para medir e lançar as horas dos agentes no ClickUp. Lê o histórico das sessões (Claude Code, Codex, Grok, Gemini) e monta a proposta sem estimar nem sobrepor tempo da mesma empresa. Gatilhos "lança as horas", "medir horas dos agentes", "horas do worker", "fechar horas da semana", "quanto tempo foi gasto na task X". NÃO use para estimar esforço nem para cobrar valor por hora.
---

# horas

Regra do dono: todo serviço executado fica rastreado com **tempo medido** no ClickUp. Nada estimado, nada duplicado na mesma empresa, cada lançamento diz o que foi feito e quando, na task certa.

**Também aciona com:** `/horas <janela|task>`, "lançar horas no ClickUp".

**Argumento:** `$ARGUMENTS`: modo e janela. Vazio → pergunte a janela.

| Pedido | Faça |
|---|---|
| fechar janela (semana, dia) | Fluxo completo, `--inicio`/`--fim` da janela |
| medir task X | Fluxo completo e filtre a saída pela task |
| fim de worker | Só **reporte** ao coordenador: agente, ID da sessão, início, fim e task. Quem lança é o fechamento em série |

`<skill-dir>` é a pasta desta `SKILL.md`; script: `<skill-dir>/scripts/horas.py` (Python 3.9+, só stdlib, sem rede). Detalhes de parsers, schemas e flags: `references/referencia-tecnica.md` (leia só para depurar ou montar `--mapa`/`--scrub`).

## Configuração (fora do repositório)

Empresas, prefixos de task e pastas vêm de `--empresas`, `$HORAS_EMPRESAS` ou `~/.config/horas/empresas.json`. Modelo: `<skill-dir>/empresas.example.json`. Workspace do ClickUp e nomes de clientes nunca entram na skill.

## Token discipline

- Leia só `proposta-lancamentos.md` para conferir; extraia do `.json` com `python3 -B -c` só no passo de lançar. Exportação do ClickUp grande: extraia com Python.
- `clickup_get_task` só para resolver ID bruto. Nunca `filter_tasks` sem `list_ids`.
- Rode o script uma vez por janela; refaça só após mudar `--mapa`, `--ids-clickup` ou `--lancamentos`.

## Safe-mode

- O script só lê históricos e escreve em `--saida`; não chama API nem lê token.
- Lançar é escrita externa: só depois da conferência e da confirmação do dono. Nunca pendência, nunca tempo do dono sem decisão dele.
- Sem prova de tempo na sessão, sem lançamento. Descrição sem dado sensível (hóspede, cliente, credencial).

## Fluxo

1. **Exportar lançamentos existentes**: `clickup_get_time_entries` com `assignee: ["any"]`, `start_date`/`end_date` (`YYYY-MM-DD`) cobrindo a janela e `workspace_id` (só se houver mais de um; pergunte ao dono), seguindo `next_start_id`. Salve JSON `[{task, start, end|duration, empresa?}]` (`duration` em ms).
2. **Rodar**:
   ```bash
   python3 -B <skill-dir>/scripts/horas.py --inicio 2026-11-30 --fim 2026-12-09T19:14 \
     --empresa acme --lancamentos existentes.json --saida "$(mktemp -d)"
   ```
   Datas sem fuso: `America/Sao_Paulo` (`--fuso` muda); `--fim` exclusivo. Padrão: todos os agentes, corte de 10 min, trecho mínimo de 60 s.
3. **Conferir** `proposta-lancamentos.md`: totais, tasks, pendências, tempo do dono, `ja_lancado_removido`, avisos. Resolva pendências com o dono (`--mapa`) e rode de novo. ID `cu:` é ID bruto: resolva com `clickup_get_task` e passe em `--ids-clickup`.
4. **Lançar**, só após confirmação do dono, um `clickup_add_time_entry` por item de `lancamentos`: `task_id` = `task`; `start` = `inicio` como `YYYY-MM-DD HH:MM` (Brasília); `duration` = `<duracao_min arredondada, mínimo 1>m`; `description` = `descricao`. Lance em série e reexporte os lançamentos logo antes (dois lançadores ao mesmo tempo duplicam).

## Fallback

| Faltou | Faça |
|---|---|
| Mapa de empresas | Diga o caminho esperado, ofereça copiar `empresas.example.json` e preencher |
| MCP do ClickUp | Gere a proposta, marque "lançamentos existentes não verificados" e não lance |
| Histórico de um agente | Siga com os demais e liste o agente ausente nos avisos |

## Output

Resumo em 5 linhas: janela e empresa; horas por task (top 5); pendências (nº e horas); tempo do dono (separado); lançados vs. propostos e o caminho de `--saida`. Dado não verificado vai marcado.

## Testes

`python3 -B -m unittest test_horas` em `<skill-dir>/scripts/` (históricos sintéticos; `-B` evita `.pyc`). Com fila de execução, rode por ela, em foreground, uma suíte por vez.
