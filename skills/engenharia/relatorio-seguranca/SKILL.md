---
name: relatorio-seguranca
description: Monta o relatório factual de um ataque ou incidente de segurança no ecossistema de um projeto em 7 pontos fixos — quem atacou, quando atacou, quando conseguiu, o que conseguiu, por que não houve alerta, por que não bloqueamos e próximos passos — com horários de Brasília (UTC-3), números que fecham a conta e evidência de log para cada afirmação. Use quando o usuário disser "houve ataque?", "o que aconteceu?", "relatório de segurança", "security report", "/relatorio-seguranca <janela ou IP>", ou quando monitoramento, alerta ou log mostrar atividade suspeita. NÃO use para comunicação externa (cliente, parceiro ou autoridade — que tem formato próprio, factual e sem atribuição interna de culpa), para corrigir a falha no código (isso é /debug-causa-raiz ou task via /criar-task) nem para consulta pontual de erro operacional sem indício de ataque (isso é /logs-gcp).
---

# relatorio-seguranca

Produz um relatório de incidente de segurança **somente leitura** e verificável. Regra de precisão: cada afirmação tem horário de Brasília (UTC-3), número que fecha a conta e origem da evidência. O que ainda não se sabe vai escrito como **não sei ainda** com quem vai descobrir — nunca "conseguiram coisas", "desde cedo" ou "vários acessos".

**Argumento:** `$ARGUMENTS` — janela de tempo, IP(s) suspeito(s), serviço ou link de alerta/incidente. Vazio → pergunte janela aproximada, serviço/projeto suspeito e IP ou indício inicial.

## Token discipline

- **Inventário primeiro:** suba até encontrar `<raiz>/.claude/ecossistema.json` (se existir, via `/onboarding-ecossistema`) e leia `gcp.projeto` e `gcp.mapa` (`.claude/ecossistema/gcp-servicos.md`). Não redescubra o que o mapa já lista; apenas valide ao vivo antes de fechar.
- **Formato compacto nos logs:** use `--format='value(...)'` no `gcloud logging read` ou `/logs-gcp` para recortes por serviço. Nunca despeje `--format=json` bruto de milhares de linhas no contexto.
- **Ordem barata → cara:** inventário de serviços → linha do tempo agregada (timestamp, serviço, status) → filtro de sucessos (`status<300`) → log da aplicação só no segundo exato das rotas sensíveis → inspeção pontual do código da rota atingida.
- **Histórico local pontual:** use `rg` pelo IP/ASN em `reports/` ou notas locais de incidentes em vez de ler relatórios antigos inteiros.

## Safe-mode

- **Somente leitura.** Nunca altere regra de firewall/WAF, variável de ambiente, tráfego, revisão, código ou banco de produção. Contenção e correção entram como itens em **Próximos passos**.
- **Sem PII nem segredos no relatório:** nunca imprima dado pessoal (CPF, e-mail, telefone, endereço), senha, token ou chave. Reporte apenas **tipos de campo**, volumes e contagens.
- **Chamadas externas declaradas:** apenas `whois` e `https://ipinfo.io/<ip>/json` recebem exclusivamente o **IP público do atacante** para identificar ASN/provedor/saída. Nunca envie log, rota interna, credencial ou dado do projeto/cliente a serviço externo.
- **Sem ação de escrita sem pedido:** salvar arquivo em `reports/seguranca/` ou atualizar task/item só com destino claro e nunca commitar relatório de incidente em repositório público.

## Fallback

- **Sem `.claude/ecossistema.json`:** descubra o projeto ativo (`gcloud config get-value project`) e liste os serviços ao vivo (`gcloud run services list --project <projeto>`, `firebase hosting:sites:list --project <projeto>` ou inventário da infra do projeto, ex.: serviços no proxy/Docker/Coolify). Dois projetos candidatos → pergunte, não chute.
- **Auth expirada, ferramenta ausente (`gcloud`, `whois`, `curl`) ou consulta com erro/limite atingido:** diga o que faltou e como resolver (ex.: `! gcloud auth login`), siga com as fontes disponíveis e marque o trecho como **não verificado** (com o motivo). Consulta que falhou ou truncou em `--limit` nunca vira "sem ataque" ou "sem sucesso".

## Passos (só leitura)

1. **Inventário de serviços.** Leia `<raiz>/.claude/ecossistema.json` e o mapa de serviços, se existirem. Antes de concluir o relatório, confirme o inventário ao vivo — serviços novos fora do mapa podem ter sido atingidos:
   ```bash
   gcloud run services list --project <projeto> --format='table(metadata.name,metadata.labels.cloud.googleapis.com/location,status.url)'
   ```
   Se o ecossistema tiver mais de um projeto GCP (ou serviços fora do GCP, como Coolify/reverse proxy), liste todos antes de consultar logs.

2. **Linha do tempo dos IPs atacantes.** Consulte cada projeto do inventário:
   ```bash
   F='timestamp>="<início UTC>" AND (httpRequest.remoteIp="<ip1>" OR httpRequest.remoteIp="<ip2>")'
   gcloud logging read "$F" --project <projeto> --limit 5000 --format='value(timestamp,resource.labels.service_name,httpRequest.status)'
   ```
   Se atingir o `--limit 5000`, quebre a janela em fatias menores para não perder eventos. Agrupe em **ondas** (intervalo > 20 min abre onda nova), converta todos os horários para Brasília (UTC-3) e confira se a soma das ondas fecha com o total por serviço. Se a infra usar proxy/load balancer, confirme se `remoteIp` é o cliente real ou o proxy.

3. **Sucessos (`2xx` em rota não pública).** Repita a consulta com `httpRequest.status<300` adicionando `httpRequest.requestMethod,httpRequest.requestUrl,httpRequest.responseSize`. Para cada rota de escrita ou de listagem, leia o log da aplicação no mesmo segundo (`timestamp>=... AND timestamp<=...`). Se vier vazio com consulta íntegra, registre explicitamente `0 sucessos verificados na janela`.

4. **Origem do atacante.** Para cada IP suspeito (somente IP público do atacante):
   ```bash
   whois -h whois.ripe.net <ip> || whois <ip>     # org, netname, origin AS
   curl -s "https://ipinfo.io/<ip>/json"          # cidade, país, ASN, org
   ```
   Cruze user agent e rotas acessadas (rotas reais e específicas indicam alvo direcionado, não varredura genérica). Busque o IP e o ASN em `reports/` e registros locais de incidentes anteriores.

5. **Proteção de borda (camada 1) e bloqueio.** Por serviço atingido, busque nos logs eventos de rate limit, WAF, bloqueio de IP ou detecção de varredura, e confira o modo configurado (desligada, observando, bloqueando ou inexistente — inspecionando apenas modo/limiar, nunca segredos). Compare requisições/minuto do ataque contra o limite configurado e verifique se a falha era de autorização/permissão no código.

6. **Alertas e monitoramento.** Verifique o estado dos alertas e canais de vigilância de cada serviço (Error Reporting, Cloud Monitoring, Sentry, bots/webhooks de alerta), validade de credenciais operacionais (`gcloud auth list`) e tasks/itens abertos de alerta ou observabilidade aguardando decisão.

7. **O que vazou ou mudou.** Inspecione o código da rota atingida e o `responseSize` em bytes para listar **tipos de campo** devolvidos — nunca os valores. Se for preciso confirmar volume ou registros alterados no banco, monte uma consulta **somente leitura** pronta para o operador rodar:
   - em `mongosh`/Compass: **uma única linha**, usando `print`/`printjson` em cada resultado (o `mongosh` só exibe o último resultado de um bloco colado);
   - em SQL: `SELECT COUNT(*)` ou projeção sem PII.

## Regras de precisão e registro

- **Assumir falhas sem rodeio:** falha nossa (inventário incompleto, camada 1 em modo observação, credencial expirada, alerta mudo) vai escrita como falha, com causa objetiva.
- **Separar o que foi verificado:** distinga explicitamente o que foi conferido direto nos logs nesta sessão do que veio de relato de terceiro/outro agente ou segue pendente.
- **Horários e contas:** sempre Brasília (UTC-3), com UTC entre parênteses só ao citar filtros/consultas. Todos os totais precisam fechar.
- **Onde registrar:** entregue o resumo nos 7 pontos no chat (e na task/item do incidente, se aplicável). Se passar de uma tela, grave o texto completo em `reports/seguranca/<assunto>-<AAAA-MM-DD>.md` (fora de repo público).

## Output

Responda **sempre nesta ordem**, usando tabelas para linhas do tempo e listas curtas para o resto:

```markdown
1. **Quem atacou:**
   - IP, provedor e ASN, VPN/datacenter, país e cidade da saída;
   - user agent;
   - conhece rotas reais? (sim/não — sinal de alvo direcionado + evidência);
   - aparece em incidente anterior? (sim/não + referência).
2. **Quando atacou:** tabela de ondas (início/fim UTC-3, serviço, total de requisições) + se continua ou parou (hora da última requisição × hora da consulta).
3. **Quando conseguiu:** tabela com hora (UTC-3), serviço e sucesso (`2xx` em rota não pública por desenho).
4. **O que conseguiu:**
   - por serviço: leu (tipos de campo e volume, nunca o dado), criou, alterou, apagou;
   - tentou e não conseguiu (com número de tentativas);
   - se há dado pessoal: tipos de campo + **"avaliar notificação LGPD"**.
5. **Por que não recebemos alerta:** alertas existentes por serviço, o que estava quebrado e itens propostos aguardando decisão (com ID).
6. **Por que não conseguimos bloquear:** por serviço — estado da camada 1 (desligada, observando, bloqueando, inexistente), req/min do ataque × limite configurado, e se era falha de permissão no código (que bloqueio por IP não resolve).
7. **Próximos passos:** numerados por urgência (**conter agora**, **corrigir hoje**, **estrutural**), cada um com dono e o que depende de aprovação.

**Depende de você:** lista numerada das decisões/ações que exigem aprovação do usuário.
```
