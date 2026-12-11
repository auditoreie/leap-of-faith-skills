---
name: checklist-seguranca
description: Aplica uma checklist de segurança incremental a um ou mais sistemas (API, front, serviço de borda) e devolve a matriz item × sistema com OK, FALTA, PARCIAL, N/A ou NV, cada célula com evidência (arquivo:linha, teste, log ou configuração de produção) e as lacunas priorizadas em crítica, alta e média. A checklist é agrupada por camada (borda/WAF, autenticação e sessão, autorização e escopo, dados e respostas, segredos, entrada e validação, logs e alertas, deploy e infraestrutura), cita OWASP ASVS 5.0, OWASP API Security Top 10 2023, OWASP Top 10:2025, cheat sheets da OWASP, OWASP CRS e a documentação do WAF, e cresce com regras aprendidas em incidentes. Use quando o usuário disser "checklist de segurança", "auditar a segurança deste sistema", "rodar a checklist nos repositórios", "o que falta de segurança", "matriz de cobertura de segurança", "security checklist", "/checklist-seguranca <repos ou sistemas>", ou depois de um incidente para acrescentar uma regra nova. NÃO use para relatar um ataque (isso é /relatorio-seguranca), para revisar um PR com veredito (isso é /julgar-pr), para varredura automática de vulnerabilidades no código (isso é o plugin de segurança ou /security-review) nem para corrigir a lacuna (isso vira task e PR próprios).
---

# checklist-seguranca

Mede um sistema contra uma checklist fixa e versionada, sem mudar nada. A checklist mora em `checklist.md`; esta página diz como aplicá-la, como provar cada célula e como a checklist cresce.

**Alvo:** `$ARGUMENTS` — sistemas a auditar (`api-pagamentos web-painel`), caminhos de repositório, ou `regra <descrição do incidente>` para só acrescentar uma regra aprendida. Vazio → pergunte quais sistemas e onde está o código que está em produção.

`<skill-dir>` é a pasta desta `SKILL.md`.

## Token discipline

- Leia `checklist.md` inteiro uma vez (é a régua). `references/fontes.md` só quando for citar número, limite ou política de terceiro.
- Comece pelos scripts, que são grep e leitura de configuração, não modelo: `scripts/rotas_nest.py` (inventário de rotas, guard global e rotas sem guard) e `scripts/config_cloudrun.sh` (tráfego, tags, ingress, nomes de env literais e de segredo). Abra arquivo só onde o script apontar.
- Uma célula por vez, com `rg -n` focado no controle. Não leia controller ou serviço inteiro.
- Relatório anterior do mesmo sistema vale como evidência histórica: marque `[R]` e não reconfira tudo, só o que mudou desde ele.

## Safe-mode

- **Somente leitura**, no código e na produção: nada de deploy, mudança de env, tráfego, tag, banco ou regra de WAF. Correção vira item da lista de lacunas.
- **Nunca imprima nem leia valor de segredo.** Na configuração, liste só **nomes** de variáveis e se vêm de cofre ou de valor literal. Força de segredo se prova pelo código que valida no boot, não lendo o valor.
- Nunca abra `.env`. Nunca chame rota de produção com escrita. Prova de bloqueio só em revisão descartável sem tráfego e com autorização explícita.
- Sem PII no relatório: tipos de campo, contagens e `arquivo:linha`, nunca o dado.

## Fallback

- Sem acesso à nuvem (auth expirada, sem permissão): siga só com o código e marque as células de configuração como `NV` (não verificado), com o motivo. Nunca transforme `NV` em `OK`.
- Não sabe qual commit está em produção: descubra pela imagem da revisão que recebe o tráfego (tag da imagem → commit). O label de commit da revisão pode estar desatualizado; a tag da imagem manda. Sem isso, audite o branch de produção e escreva qual foi.
- Stack que não é NestJS: o `rotas_nest.py` não serve; faça o inventário de rotas com `rg` no padrão do framework e diga como fez.

## Passos

1. **Base.** Para cada sistema: commit em produção (imagem → commit), branch, serviço e região.
   ```bash
   bash <skill-dir>/scripts/config_cloudrun.sh <servico> <projeto> <regiao>
   git -C <repo> fetch origin && git -C <repo> archive <commit> | tar -x -C <pasta-temporaria>
   ```
   Audite a cópia extraída, não o working tree (que costuma estar em outro commit).
2. **Inventário de rotas.**
   ```bash
   python3 <skill-dir>/scripts/rotas_nest.py <pasta>/src --public-decorators Public,PublicRoute
   ```
   Confira à mão: o guard global **nega** rota sem metadado? (Um guard global que faz `if (!roles) return true` deixa tudo público.) Cada rota "SEM GUARD" é pública de propósito?
3. **Célula por célula.** Para cada item de `checklist.md`, aplique o "Como verificar" e anote o estado:

   | Estado | Quando |
   |---|---|
   | OK | o controle existe **e** está ligado em produção, com evidência |
   | PARCIAL | existe em parte, ou o código existe e a flag está em observar/desligada |
   | FALTA | não existe em produção (código só em branch ou PR conta como FALTA) |
   | N/A | não se aplica ao sistema (diga por quê) |
   | NV | não verificado nesta rodada (diga o que faltou) |

   Evidência aceita: `arquivo:linha` do commit em produção, nome da env e valor da flag (nunca de segredo), teste que prova, linha de log com horário. "O PR corrigiu" sem o commit estar na imagem em produção não é evidência.
4. **Prioridade de cada FALTA ou PARCIAL.**
   - **Crítica:** explorável hoje, de fora, sem credencial, com efeito em dinheiro, segredo ou dado pessoal em massa.
   - **Alta:** explorável com uma credencial comum ou uma pré-condição, ou falta um controle que impediria um incidente já ocorrido.
   - **Média:** defesa em profundidade, higiene ou controle que reduz tempo de detecção.
5. **Regra nova** (`$ARGUMENTS` = `regra …`, ou um incidente apareceu durante a rodada): acrescente o item em `checklist.md` na camada certa, com ID novo, fonte oficial se houver e a linha em **Regras aprendidas** abaixo (data, tipo de incidente, regra genérica, ID). Nome de cliente, sistema, pessoa, IP ou e-mail não entram aqui: ficam no relatório do projeto.

## Output

Arquivo `.md` (no local de relatórios do projeto, nunca no repositório auditado) com:

```
# Checklist de segurança — <sistemas> — <data>
Base: <sistema> = <serviço/revisão> · commit <sha> (como foi verificado)
## Matriz
| ID | Controle | <sist. 1> | <sist. 2> | … |
| B1 | … | OK `arquivo:linha` | FALTA (env ausente) | … |
## Lacunas (crítica → média)
| # | Prioridade | Sistema | Item | O que falta | Evidência | Correção sugerida |
## Contagem
| Sistema | OK | PARCIAL | FALTA | N/A | NV |
## Não verificado e por quê
## Fontes (URL e versão)
```

No chat: contagem por sistema, as 10 lacunas mais graves em uma linha cada e o caminho do arquivo.

## Regras aprendidas

Cada linha veio de um incidente real. Nova regra entra aqui e em `checklist.md`, nunca no lugar de uma antiga.

| Data | Tipo de incidente | Regra | Item |
|---|---|---|---|
| 2026-11-30 | Varredura achou rota pública herdada que devolvia o cadastro com credenciais de integração | Resposta por lista do que pode sair; rota pública inventariada por teste | D1, A1 |
| 2026-11-30 | Varredura bateu em rota de teste e de bypass | Rota de teste fora da produção ou atrás de kill-switch e papel máximo | B8 |
| 2026-12-03 | Segredo de assinatura de sessão curto adivinhado; token de administrador forjado | Segredo aleatório longo validado no boot; papel relido do banco a cada requisição | A2, A4 |
| 2026-12-03 | Atacante cadastrou e trocou e-mails para domínio descartável | Recusar domínio descartável no cadastro e na troca de e-mail | A9 |
| 2026-12-03 | Saque feito com sessão forjada | Segundo fator em toda saída de dinheiro; validação externa da saída | A8, A10 |
| 2026-12-05 | Documentação interna da API entregou o mapa das rotas | Docs fechadas em produção | B6 |
| 2026-12-05 | Segredo de servidor embutido no front e no repositório | Segredo só no cofre; scanner de segredos no repositório | S1, S2, S4 |
| 2026-12-07 | Rota pública de app do cliente final devolvia credenciais em massa | Lista branca de campos e limite por consulta pública | D1, B2 |
| 2026-12-07 | Prova do ataque perdida por retenção de log de 1 dia | Retenção de pelo menos 30 dias (adotado 365) | L3 |
| 2026-12-07 | IP forjado em `X-Forwarded-For` | IP só pelo hop confiável, contado da direita | B4 |
| 2026-12-08 | Cadastro público aceitou papel vindo do corpo; contas de administrador criadas | Papel nunca vem do corpo; aviso imediato de papel elevado | Z2, Z4 |
| 2026-12-08 | Um sistema sem a camada de borda virou o caminho do atacante | Camada de borda igual em todos os sistemas | B1, B2, B3 |
| 2026-12-08 | Código de recuperação de senha escrito no log | Log sem código, token ou segredo | L1, A7 |
| 2026-12-09 | Índice criado à mão apagado pela sincronização do schema | Schema e índices só no schema, pelo processo padrão | I3 |
| 2026-12-09 | Alerta afirmava estado que já tinha mudado | Texto de alerta revisado a cada mudança de estado | L4 |
| 2026-12-11 | Rota de leitura e de edição devolvia credencial de integração | Credencial só de escrita; vazio mantém o valor atual | D2 |
| 2026-12-11 | Filtro e ordenação aceitavam qualquer campo do modelo | Filtro e ordenação por lista de campos permitidos | E2 |
| 2026-12-11 | Saque possível por script com sessão válida | Ação de dinheiro só do app oficial em navegador real; script é bloqueado | A10 |
| 2026-12-11 | Auditoria: tags de revisões candidatas antigas continuavam servindo código vulnerável | Remover a tag depois da virada | I2 |
| 2026-12-11 | Recurso desativado continuava operando em rotas públicas | Desativado não opera; toda rota pública e cálculo checa "ativo" | Z5 |
| 2026-12-11 | Auditoria: guard global liberava rota sem metadado de papel | Guard global nega por padrão; pública só com decorator | A1 |
