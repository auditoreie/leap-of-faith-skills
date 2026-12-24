# ADR-{{NNNN}}: {{TÍTULO — a decisão em 6 a 10 palavras}}

- **Status:** Proposto
- **Risco:** {{normal | alto}}
- **Data:** {{AAAA-MM-DD}}
- **Proposto por:** {{nome}}
- **Decidido por:** pendente
- **Data de reavaliação:** {{AAAA-MM-DD}}
- **Substitui:** nenhum
- **Task (ClickUp):** {{URL da task}}
- **PR:** {{URL do PR, ou "pendente" até abrir}}

<!-- Substitui: "nenhum" ou ADR-NNNN (vírgula para vários); o ADR antigo passa a "Substituído por ADR-<este>". -->

## Contexto

{{2 a 4 frases. Por que essa decisão apareceu? Restrições, prazos, ADRs anteriores ([[ADR-XXXX]]).}}

## Decisão

{{O que foi escolhido, em um parágrafo.}}

**Alternativas consideradas:**

- **{{Alternativa A}}** — descartada porque {{motivo}}.
- **{{Alternativa B}}** — descartada porque {{motivo}}.

## Consequências

**Positivas:**
- {{O que melhora}}

**Negativas:**
- {{O custo que aceitamos. Obrigatório: sem consequência negativa, a decisão não foi real.}}

**Próximos passos:**
- {{Tasks sugeridas}}

## Segurança e LGPD

Preencha todos os itens. "não se aplica: <motivo>" vale; deixar em branco ou com o marcador de preenchimento do modelo não.

- **Ameaças e abuso:** {{quem pode abusar disso e como; limites de taxa, falha segura}}
- **Controle de acesso e IDOR:** {{quem pode ler/alterar; o ID da URL/payload é checado contra o dono?}}
- **Isolamento entre clientes (multi-tenant):** {{toda query filtra por cliente/hotel? há risco de vazar dados de outro cliente?}}
- **Segredos e credenciais:** {{onde ficam, como rotacionam; nada em código, log ou imagem}}
- **Dados pessoais (LGPD):** {{quais dados pessoais, base legal, retenção, minimização}}
- **Validação de entrada:** {{o que é validado nas fronteiras (DTO, schema, upload)}}
- **Logs:** {{o que vai para log; nenhum dado pessoal, token ou segredo}}

## Resultado

Pendente — preencher na reavaliação (`adr review <n>`): a decisão se confirmou? o que mudou?
