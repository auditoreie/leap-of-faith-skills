# ADR-????: Baseline — o que este repositório é e faz

- **Status:** Proposto
- **Risco:** normal
- **Data:** {{AAAA-MM-DD}}
- **Proposto por:** {{nome}}
- **Decidido por:** pendente
- **Data de reavaliação:** {{AAAA-MM-DD}}
- **Substitui:** nenhum
- **Task (ClickUp):** {{URL da task}}
- **PR:** pendente

## Contexto

Registro fundador do repositório: o que o projeto faz, a stack e as capacidades visíveis na superfície. Não é auditoria do código; ADRs futuros partem daqui.

## Decisão

Adotar este mapa de superfície como ponto de partida e ratificar ou revisar, por ADR próprio, cada decisão implícita listada abaixo.

**Finalidade:** {{1 a 3 frases, do README: para quem é, qual problema resolve.}}

**Stack (superfície):**
- **Linguagem / runtime:** {{ex.: Node 22}}
- **Frameworks:** {{do manifesto}}
- **Armazenamento:** {{só se óbvio}}
- **Serviços externos:** {{só os de alta confiança}}
- **Deploy:** {{dos arquivos de config}}

**Estrutura (só o topo):**

```
{{pastas e arquivos do topo, com uma linha cada}}
```

**Capacidades (visíveis na superfície):**
- {{o que o repo faz, ancorado em um ponto de entrada ou manifesto; seja conservador}}

**Integrações conhecidas:**
- {{adaptador/SDK/API claramente ligado; sem especulação}}

**Decisões implícitas a ratificar** (omita a seção se não houver):
- **{{Tema}}**: {{o que a config mostra}}. ADR sugerido: `{{slug}}`.

**Lacunas e oportunidades** (dos smell tests; omita se não houver):
- `[lacuna]` {{o que falta}}. Task sugerida: `{{slug}}`.

**Alternativas consideradas:**
- **Não registrar o estado atual** — descartada: ADRs futuros ficariam sem ponto de partida.

## Consequências

**Positivas:**
- Quem chega (pessoa ou agente) tem um começo; decisões implícitas ficam visíveis.

**Negativas:**
- Parte do mapa pode estar imprecisa por vir só da superfície; corrija por ADR novo.
- Os smell tests são heurísticas e geram falsos positivos.

**Próximos passos:**
- Um por item de "decisões implícitas" e "lacunas" (via `adr new` e `/criar-task`).

## Segurança e LGPD

- **Ameaças e abuso:** não se aplica: documento descritivo, sem mudança de comportamento
- **Controle de acesso e IDOR:** não se aplica: documento descritivo, sem mudança de comportamento
- **Isolamento entre clientes (multi-tenant):** não se aplica: documento descritivo, sem mudança de comportamento
- **Segredos e credenciais:** não se aplica: documento descritivo; não copie valores de config nem de `.env`
- **Dados pessoais (LGPD):** não se aplica: documento descritivo, sem dado pessoal
- **Validação de entrada:** não se aplica: documento descritivo, sem mudança de comportamento
- **Logs:** não se aplica: documento descritivo, sem mudança de comportamento

## Resultado

Pendente — preencher na reavaliação (`adr review <n>`): o mapa continua fiel ao repositório?
