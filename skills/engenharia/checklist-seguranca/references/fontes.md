# Fontes da checklist

Leia só ao citar número, limite ou política de terceiro. Toda linha foi aberta e conferida na data indicada; ao atualizar uma versão, troque a data e confira de novo os IDs citados no `checklist.md`.

| Fonte | Versão | URL | O que se usa dela | Conferido em |
|---|---|---|---|---|
| OWASP ASVS | 5.0.0 (publicada em 30/05/2025; última estável) | https://owasp.org/www-project-application-security-verification-standard/ · CSV oficial: https://github.com/OWASP/ASVS/releases/download/v5.0.0_release/OWASP_Application_Security_Verification_Standard_5.0.0_en.csv | IDs `capítulo.seção.req`; forma de citar com versão: `v5.0.0-1.2.5` | 2026-12-11 |
| OWASP API Security Top 10 | 2023 | https://owasp.org/API-Security/editions/2023/en/0x11-t10/ | API1 (BOLA) a API10 (Unsafe Consumption of APIs) | 2026-12-11 |
| OWASP Top 10 | 2025 (https://owasp.org/Top10/ redireciona para a edição 2025) | https://top10.owasp.org/2025/ | A01 Broken Access Control, A02 Security Misconfiguration, A03 Software Supply Chain Failures, A06 Insecure Design, A08 Software or Data Integrity Failures, A09 Security Logging and Alerting Failures, A10 Mishandling of Exceptional Conditions | 2026-12-11 |
| Authentication Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html | "an application must respond with a generic error message" em login, reset e recuperação, inclusive cadastro | 2026-12-11 |
| Session Management Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html | "Session identifiers must have at least 64 bits of entropy" | 2026-12-11 |
| Logging Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html | Não registrar direto: identificadores de sessão, access tokens, dado pessoal sensível, senhas, userinfo de URL | 2026-12-11 |
| Secrets Management Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html | Centralizar o armazenamento; "Risk-Based Automated Rotation" para credenciais estáticas e chaves | 2026-12-11 |
| Credential Stuffing Prevention Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/Credential_Stuffing_Prevention_Cheat_Sheet.html | MFA como a defesa mais eficaz (cita análise da Microsoft: teria parado 99,9% dos comprometimentos de conta) | 2026-12-11 |
| REST Security Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/REST_Security_Cheat_Sheet.html | "Return 429 Too Many Requests HTTP response code if requests are coming in too quickly" | 2026-12-11 |
| Mass Assignment Cheat Sheet | página viva | https://cheatsheetseries.owasp.org/cheatsheets/Mass_Assignment_Cheat_Sheet.html | Allow-list dos campos que podem ser atribuídos | 2026-12-11 |
| OWASP Core Rule Set (CRS) | v4.31.0 (última release, 23/11/2026) | https://github.com/coreruleset/coreruleset/releases · https://coreruleset.org/docs/2-how-crs-works/2-2-paranoia_levels/ · https://coreruleset.org/docs/2-how-crs-works/2-1-anomaly_scoring/ | 4 níveis de paranoia; PL1 "hardly ever trigger a false alarm"; bloqueio quando o anomaly score atinge o limiar | 2026-12-11 |
| Google Cloud Armor — WAF rules | doc viva | https://cloud.google.com/armor/docs/waf-rules | Regras pré-configuradas baseadas no CRS; recomenda a versão 4.22 (3.3 e 3.0 seguem suportadas) | 2026-12-11 |
| Google Cloud Armor — rate limiting | doc viva | https://cloud.google.com/armor/docs/rate-limiting-overview | Dois tipos: throttle e rate-based ban (banimento temporário por cliente) | 2026-12-11 |
| Google Cloud Armor — visão geral | doc viva | https://cloud.google.com/armor/docs/cloud-armor-overview | Parte dos recursos exige global external Application Load Balancer ou classic Application Load Balancer | 2026-12-11 |
| Cloud Run — ingress | doc viva | https://cloud.google.com/run/docs/securing/ingress | Caminhos de entrada: URL padrão `run.app` ("which you can disable"), domain mapping e load balancer; todos sujeitos ao ingress setting | 2026-12-11 |
| Cloud Run — Cloud Armor | doc viva | https://cloud.google.com/run/docs/securing/cloud-armor | Proteção do serviço por Cloud Armor via load balancer | 2026-12-11 |
| Cloud Logging — cotas e limites | doc viva | https://cloud.google.com/logging/quotas | Bucket com a retenção padrão guarda 30 dias | 2026-12-11 |
| Cloudflare WAF | doc viva | https://developers.cloudflare.com/waf/ · https://developers.cloudflare.com/waf/managed-rules/reference/owasp-core-ruleset/ · https://developers.cloudflare.com/waf/rate-limiting-rules/ | O "Cloudflare OWASP Core Ruleset" implementa o CRS 3.3.0 e é "prone to false positives"; recursos de rate limiting variam por plano (Free, Pro, Business, Enterprise) | 2026-12-11 |

## Como escolher o WAF (resumo das fontes acima)

- Serviço em Cloud Run: Cloud Armor só protege o que passa pelo load balancer. Sem desativar a URL padrão ou restringir o ingress, o WAF é contornável (doc de ingress).
- Começar com as regras pré-configuradas na versão recomendada do CRS, nível de paranoia 1, em modo de observação, e só depois bloquear (doc de paranoia levels).
- Cloudflare: o ruleset OWASP dele é CRS 3.3.0 e a própria doc avisa de falso positivo; rate limiting depende do plano contratado.
- WAF de borda não substitui os controles da aplicação (B1 a B4): o IP que decide é o do hop confiável, e a lista de bloqueio e o limite por rota sensível continuam na aplicação.
