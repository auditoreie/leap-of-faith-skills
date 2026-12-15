# Requisitos de segurança da spec e casos de teste correspondentes

Checklist comum a todo repositório. As regras de `## Regras de segurança` do `.claude/gates.md`
somam-se a estas, nunca as substituem. Para cada item que se aplica à feature, a spec registra o
requisito e o TDD ganha pelo menos um caso de teste da coluna da direita. Item que não se aplica
vai para a spec como "n/a — <motivo em uma linha>", nunca some em silêncio.

Referência: OWASP Top 10 2021, <https://owasp.org/Top10/> e OWASP ASVS,
<https://owasp.org/www-project-application-security-verification-standard/>.

| Tema (OWASP) | Requisito na spec | Caso de teste mínimo |
|---|---|---|
| Autorização (A01) | Quem pode executar a ação, checado no servidor, por recurso | sem credencial → 401; credencial sem papel → 403; dono de outro recurso → 403/404 |
| Multi-tenant (A01) | Toda leitura e escrita filtra pelo tenant do token, nunca pelo do corpo | usuário do tenant A tenta ler, alterar e listar dado do tenant B → negado e lista sem vazamento |
| Validação nas fronteiras (A03) | Schema de entrada em toda borda (HTTP, fila, webhook, arquivo) com tipo, tamanho e formato | payload malformado, campo extra, tamanho acima do limite, tipo trocado → 400 sem efeito colateral |
| Injeção (A03) | Query parametrizada; nada de entrada concatenada em query, comando ou template | entrada com operador de consulta ou metacaractere é tratada como literal |
| Autenticação (A07) | Origem da identidade (token, sessão, assinatura de webhook) e expiração | token expirado, assinatura inválida, webhook sem HMAC → rejeitado |
| Dados sensíveis / PII (A02) | Campos sensíveis listados; onde são mascarados; o que nunca vai a log ou resposta | log e resposta de erro não contêm os campos listados |
| Segredos (A05) | Segredo só por variável de ambiente ou cofre; nunca em código, teste ou fixture | fixture usa valor falso; `scripts/diff_local.py` sem achado (ou gitleaks, se o repo tiver); scanner indisponível = "não rodado" |
| Configuração (A05) | Default seguro: feature nova atrás de toggle default-OFF quando o rollout precisa | toggle desligado → comportamento antigo intacto |
| Dependências (A06) | Dependência nova justificada e com versão fixada | auditoria do gerenciador sem vulnerabilidade alta nova |
| Integridade (A08) | Dado externo verificado antes de agir (assinatura, idempotência) | mesma mensagem duas vezes → um efeito só |
| Logs e auditoria (A09) | Ação sensível gera evento auditável sem PII | ação registrada com ator, recurso e resultado |
| SSRF (A10) | URL vinda do usuário só para hosts permitidos | URL interna ou de metadados de nuvem → recusada |

## Regras para o teste de segurança

- Asserção no efeito observável: status, corpo e **estado do banco inalterado** depois da negação.
  Só checar o status deixa passar escrita feita antes da recusa.
- Um caso por vetor. "Testa segurança" não é nome de teste; "usuário do tenant A não lê pedido do
  tenant B" é.
- Dado de teste sintético. CPF, cartão e e-mail de fixture vêm de gerador ou de valor reservado,
  nunca de dado real.
