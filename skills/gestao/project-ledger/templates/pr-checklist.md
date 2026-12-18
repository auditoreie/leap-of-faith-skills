<!-- Trecho para colar em .github/pull_request_template.md -->

## Decisão de arquitetura ou segurança

- [ ] Esta mudança **não** altera arquitetura nem segurança.
- [ ] Altera: ADR linkado aqui → {{link do ADR em docs/adr/}}

> Exige ADR: dinheiro, autenticação, credencial, dados de vários clientes (multi-tenant),
> schema ou migração, dependência nova de produção, mudança de padrão entre módulos.
> Nesses casos de risco alto, quem aceita o ADR é o owner.

### Antes do merge (quem mergeia: dev ou bot de release)

- [ ] Branch atualizada com o destino (`git fetch` e `git merge` do destino).
- [ ] Número definitivo atribuído com `scripts/check-adr.sh docs/adr --proximo` (ADR provisório renomeado).
- [ ] `scripts/check-adr.sh docs/adr --estrito` retornou OK **nessa árvore atualizada**.
- [ ] Um aceite de cada vez: se outro ADR entrou no destino nesse meio-tempo, repita a atualização e o número.
