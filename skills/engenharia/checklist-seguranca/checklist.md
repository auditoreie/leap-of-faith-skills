# Checklist de segurança

Régua da skill `checklist-seguranca`. Cada item: o controle, como verificar (com a evidência esperada) e a fonte. Fonte "Regra aprendida dd/mm/aaaa" = item nascido de incidente, descrito na seção **Regras aprendidas** da `SKILL.md`. URLs e versões das fontes em `references/fontes.md`.

Siglas das fontes: **ASVS** = OWASP ASVS 5.0.0 (citar como `v5.0.0-<capítulo>.<seção>.<req>`); **APIn:2023** = OWASP API Security Top 10 2023; **Ann:2025** = OWASP Top 10:2025; **CS** = OWASP Cheat Sheet; **CRS** = OWASP Core Rule Set.

Itens novos entram no fim da camada, com o próximo número. ID não é reaproveitado: item que deixou de valer é marcado `(retirado em dd/mm/aaaa: motivo)`.

## 1. Borda e WAF (B)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| B1 | Lista de bloqueio de IP por configuração, a mesma em todos os sistemas, com modos desligado, observar e bloquear e um kill-switch | Middleware de borda no código + env da lista e do modo na revisão em produção; contagem de entradas igual entre sistemas | ASVS 2.4.1; API4:2023; Regra aprendida 08/12/2026 |
| B2 | Limite por IP (e por conta, onde houver) em login, cadastro, recuperação de senha, verificação de código e consultas públicas, com resposta 429 | Guard ou middleware de limite + teste que recebe 429; flag ligada em produção | ASVS 6.3.1, 6.6.3, 2.4.1; API4:2023; REST Security CS (429) |
| B3 | Detecção e bloqueio temporário de varredura (rajada de 401, 403 e 404 por IP) | Código do detector + evento de log com nome fixo + modo em produção | ASVS 2.4.1; CRS (anomaly scoring); Cloud Armor (rate-based ban) |
| B4 | IP do cliente tirado só do hop confiável do proxy (`X-Forwarded-For` contado da direita); o valor que o cliente escreve é ignorado | Helper único de IP; `rg -n "x-forwarded-for\|trust proxy"`; `trust proxy` = `true` sem número de hops é PARCIAL | ASVS 15.3.4, 4.1.3; Regra aprendida 07/12/2026 |
| B5 | WAF gerenciado (CRS, nível de paranoia 1 em detecção antes de bloquear) na frente do serviço, sem caminho que o contorne | Política do WAF ligada ao balanceador; URL padrão do serviço desativada ou ingress restrito ao balanceador | CRS (paranoia levels); Cloud Armor (WAF rules, CRS 4.22); Cloud Run (ingress) |
| B6 | Documentação interna da API (Swagger/OpenAPI) fechada em produção; só a documentação pública intencional fica aberta | Condição de montagem do Swagger no `main` + env em produção | ASVS 13.4.5; API9:2023; Regra aprendida 05/12/2026 |
| B7 | CORS com lista fixa de origens nas rotas autenticadas | `enableCors` com `origin` por lista; `origin: '*'` ou sem `origin` é FALTA | ASVS 3.4.2; A02:2025 |
| B8 | Rotas de teste, depuração e bypass fora da produção (ou atrás de kill-switch e do papel mais alto) | `rg -n "test\|debug\|bypass" -g '*.controller.ts'` no commit de produção | ASVS 13.4.2, 15.2.3; Regra aprendida 30/11/2026 |

## 2. Autenticação e sessão (A)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| A1 | Autenticação obrigatória por padrão: guard global que **nega** rota sem metadado; rota pública só com decorator explícito; teste que inventaria as públicas | `scripts/rotas_nest.py`; ler o guard global (um `return true` quando não há papel torna tudo público) | ASVS 8.2.1, 8.3.1; API5:2023; A01:2025; Regra aprendida 11/12/2026 |
| A2 | Segredo de assinatura de token aleatório e longo (≥ 256 bits), sem valor padrão no código, validado no boot (o serviço não sobe com segredo curto) | Validação de env no boot (`MinLength` ou equivalente); segredo referenciado do cofre | ASVS 9.1.1, 11.2.3, 13.3.1; Regra aprendida 03/12/2026 |
| A3 | Token verificado com lista fixa de algoritmos e validade, inclusive na renovação | `jwt.verify`/estratégia com `algorithms`; refresh confere expiração | ASVS 9.1.2, 9.2.1, 7.2.1 |
| A4 | Usuário, status e papéis relidos do armazenamento confiável a cada requisição; conta desativada perde a sessão na hora | Estratégia/guard consulta o banco (com cache curto); o papel do payload não decide | ASVS 8.3.2, 7.4.2; Regra aprendida 03/12/2026 |
| A5 | Sessão curta e documentada (inatividade e máximo absoluto); renovação com validade e revogação | Env de expiração em produção; teste de refresh vencido e revogado | ASVS 7.1.1, 7.3.1, 7.3.2, 7.4.1 |
| A6 | Resposta genérica em login, cadastro e recuperação (sem revelar se a conta existe) | Mensagens e status iguais nos ramos; rotas "existe e-mail/documento" públicas são PARCIAL | ASVS 6.3.8; Authentication CS (generic error message) |
| A7 | Códigos de recuperação e de verificação: aleatórios (CSPRNG), uso único, validade curta, teto de erros, fora da URL e do log | Gerador, TTL, contador de erros; `rg` do código em logger e em `@Param` | ASVS 6.5.1, 6.5.3, 6.5.5, 6.6.3, 14.2.1 |
| A8 | Segundo fator nas ações críticas (saída de dinheiro, troca de e-mail, credencial, papel) | Guard de ação crítica + flag em produção + quem está obrigado | ASVS 6.3.3, 7.5.1, 7.5.3; Credential Stuffing Prevention CS (MFA) |
| A9 | Cadastro e troca de e-mail recusam domínio descartável e, quando possível, domínio inexistente | Lista de domínios + política aplicada nos pontos de cadastro e troca | Regra aprendida 03/12/2026 e 08/12/2026 |
| A10 | Ação de dinheiro só pelo app oficial em navegador real (atestação do app ou token de uso único emitido na tela); o que vier de script é bloqueado, não só alertado | Guard da rota de saída + modo em produção (observar = PARCIAL) | API6:2023; ASVS 2.4.1, 2.4.2; Regra aprendida 11/12/2026 |

## 3. Autorização e escopo (Z)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| Z1 | Escopo por tenant (cliente, conta, unidade) em toda leitura e escrita por id: o servidor compara o tenant do recurso com o da sessão, nunca com o do corpo ou da query | Helper de escopo chamado em cada handler com `:id`; teste de acesso cruzado | ASVS 8.2.2, 8.4.1; API1:2023; A01:2025 |
| Z2 | Papel e campos privilegiados nunca vêm do corpo em cadastro público; ninguém concede papel acima do próprio | DTO de cadastro sem `role`; regra de teto no serviço; teste | ASVS 15.3.3, 8.2.3; API3:2023; Regra aprendida 08/12/2026 |
| Z3 | Funções administrativas restritas por papel no servidor (não basta estar logado) | Decorator de papel nas rotas de gestão, envio em massa e configuração | ASVS 8.2.1; API5:2023 |
| Z4 | Aviso imediato, no canal de segurança e por e-mail, de criação ou promoção a papel elevado | Emissor no ponto de criação e edição de papel + flag ligada em produção | A09:2025; Regra aprendida 08/12/2026 |
| Z5 | Tenant desativado não opera: rotas públicas, vitrine, venda e cálculos financeiros checam "ativo" | `rg` do campo de ativo nas rotas públicas e no cálculo de repasse | ASVS 8.3.2; Regra aprendida 11/12/2026 |

## 4. Dados e respostas (D)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| D1 | Resposta por lista do que pode sair (`select`/DTO de saída), nunca o registro inteiro, `include` sem `select` ou spread do modelo | `rg -n "include: \{|\.\.\.(entity|record|user|rest)"` nos handlers; teste de contrato da resposta | ASVS 15.3.1, 14.2.6; API3:2023 |
| D2 | Credencial e segredo de integração só de escrita: nunca em resposta de leitura nem de escrita; a tela mostra só "configurado" e aceita valor novo; campo vazio mantém o atual | Teste com valor-sentinela em GET e PUT; DTO de saída sem o campo | ASVS 14.2.6, 8.2.3; Regra aprendida 11/12/2026 |
| D3 | Anteparo global que remove campos sensíveis por nome em toda resposta (segunda linha, não substitui D1) | Interceptor global + teste com sentinelas | ASVS 14.2.6; Regra aprendida 03/12/2026 |
| D4 | Credenciais de terceiros cifradas em repouso (cifra autenticada), chave fora do banco, campos gêmeos para permitir rollback | Accessor único de cifra + flag em produção + contagem de cifrados × texto puro (só contagem) | ASVS 14.2.4, 13.3.1 |
| D5 | Dado sensível fora da URL e da query (token, código, e-mail, documento) | `rg -n "@Param\('(token|email|cpf|code)"` e `?token=` | ASVS 14.2.1 |
| D6 | Erro genérico para o cliente, sem stack nem mensagem interna | Filtro global de exceção; `rg -n "error: err\[.message.\]\|err.message"` em respostas | ASVS 16.5.1; A10:2025 |

## 5. Segredos (S)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| S1 | Segredos no cofre, referenciados pelo serviço; nenhum valor literal na configuração de deploy | `scripts/config_cloudrun.sh`: nomes com cara de segredo em env literal = FALTA | ASVS 13.3.1, 13.3.2; Secrets Management CS |
| S2 | Segredos fora do repositório e do histórico; scanner de segredos versionado (pre-commit e CI) | Config do scanner no repo; varredura do histórico; credencial que já esteve no git foi trocada | Secrets Management CS; Regra aprendida 05/12/2026 |
| S3 | Inventário dos segredos críticos com plano de rotação; rotação depois de exposição (troca do segredo de sessão derruba as sessões) | Documento de segredos e datas de troca | ASVS 13.1.4, 13.3.4; Secrets Management CS (rotação automatizada por risco) |
| S4 | Nenhum segredo de servidor no bundle do front | `rg` de nomes de segredo em `environments/` e no build do front | ASVS 13.3.1; Regra aprendida 05/12/2026 |
| S5 | Segredos distintos por ambiente (dev não usa o valor de produção) | Nomes de segredo por ambiente no cofre (sem ler valor) | ASVS 13.3.2; Regra aprendida 05/12/2026 |

## 6. Entrada e validação (E)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| E1 | Validação global por lista de campos (whitelist e recusa de campo desconhecido) | `ValidationPipe({ whitelist: true, forbidNonWhitelisted: true })` global ou equivalente | ASVS 2.2.1, 15.3.3; Mass Assignment CS (allow-list) |
| E2 | Filtro, ordenação e projeção só por campos permitidos | `rg -n "filterBy\|sortBy\|orderBy"` com lista fixa | ASVS 15.3.3, 8.2.3; Regra aprendida 11/12/2026 |
| E3 | Webhooks de entrada autenticados (assinatura ou token) com comparação em tempo constante e idempotência | Verificação no início do handler; teste sem token = 401 | API10:2023; A08:2025 |
| E4 | Chamadas de saída só para destinos permitidos; sem seguir redirecionamento sem querer | Lista de hosts permitidos no cliente HTTP | ASVS 13.2.4, 15.3.2; API7:2023 |

## 7. Logs e alertas (L)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| L1 | Log sem senha, token, código de recuperação, segredo nem dado pessoal sem máscara | `rg` de `logger` com `token\|password\|code`; amostra de log em produção | ASVS 16.2.5; Logging CS (o que não registrar) |
| L2 | Eventos de segurança com nome fixo, em JSON, com horário UTC, ator, IP e rota (login falho, bloqueio, varredura, limite) | Catálogo de eventos no código + uma linha real de log | ASVS 16.2.1, 16.2.2, 16.3.1, 16.3.3 |
| L3 | Retenção de log de pelo menos 30 dias (adotado: 365) e log protegido contra alteração | Retenção do bucket de log do projeto | ASVS 16.4.2; Cloud Logging (retenção); Regra aprendida 07/12/2026 |
| L4 | Alertas em três níveis (alerta, atenção, informativo), menção à equipe só no que exige ação, texto verdadeiro e revisado a cada mudança de estado | Catálogo de alertas + texto atual comparado ao estado da produção | A09:2025; ASVS 16.4.3; Regra aprendida 09/12/2026 |
| L5 | Relatório diário de bloqueios (falso positivo, reincidência) e vigilância que não depende de uma máquina pessoal | Relatório do dia cobre o sistema; vigia roda em servidor | A09:2025; ASVS 16.4.3; Regra aprendida 08/12/2026 |
| L6 | Trilha de auditoria das ações críticas com ator, IP, antes e depois | Serviço de auditoria chamado nas ações de dinheiro, papel e credencial | ASVS 16.2.1, 16.3.2 |

## 8. Deploy e infraestrutura (I)

| ID | Controle | Como verificar | Fonte |
|---|---|---|---|
| I1 | Gate de segurança no release (varredura do branch); crítico e alto não sobem; evidência guardada fora do repositório | Registro da varredura do commit publicado | Regra aprendida 04/12/2026 |
| I2 | Publicação por revisão candidata sem tráfego, teste na URL da tag, virada e remoção das tags antigas (cada tag serve o código antigo) | `scripts/config_cloudrun.sh`: tags em revisões com 0% = FALTA | API9:2023; Regra aprendida 11/12/2026 |
| I3 | Schema e índices só declarados no schema e aplicados pelo processo padrão, nunca à mão nem em tempo de execução | `rg -n "createIndex\|ensureIndex"` fora de migração | A02:2025; Regra aprendida 09/12/2026 |
| I4 | Banco sem acesso público por IP (rede privada ou lista de IPs permitidos) | Configuração de rede do banco | ASVS 13.2.2; A02:2025 |
| I5 | Dependências sem CVE crítica ou alta, com inventário (SBOM) e prazo de correção | `npm audit --omit=dev` ou equivalente, em fila, sem paralelismo | ASVS 15.1.1, 15.1.2, 15.2.1; A03:2025 |
| I6 | Todo controle novo atrás de flag com kill-switch, entrando em observar antes de bloquear | Env de modo e default seguro no código | Regra aprendida 07/12/2026 |
| I7 | Cabeçalhos de segurança nas respostas (HSTS, `nosniff`) | `rg -n "helmet\|Strict-Transport-Security"`; cabeçalho de uma resposta real | ASVS 3.4.1, 3.4.4 |
| I8 | Front com aviso de versão nova e invalidação de cache (a correção chega ao usuário) | Checagem de versão no front + cache do HTML | Regra aprendida 08/12/2026 |
