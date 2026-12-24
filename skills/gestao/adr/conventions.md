# adr — convenções

Lazy-load. Abra só ao migrar, em dúvida de regra ou antes de violar uma convenção.

## Voz do ADR

Voz do time, no presente ou passado, nunca futuro ("vamos…").

- **Título:** a decisão em 6 a 10 palavras, não o tema. Ruim: "Abordagem de streaming". Bom: "Adotar streaming simulado no cliente no MVP, SSE depois".
- **Contexto:** por que a decisão apareceu, em 2 a 4 frases. Sem repetir o óbvio.
- **Decisão:** o que foi escolhido **e o que foi descartado, com o motivo**. É aqui que mora o valor.
- **Consequências:** positivas, negativas, próximos passos. Sem negativa nomeada, a decisão não foi real.

## Status e decisão

| Status | Significado |
|---|---|
| `Proposto` | Nasce no PR. Arquivo `proposto-<slug>.md`, `Decidido por: pendente`. |
| `Aceito` | Passa a este no merge, com número definitivo e `Decidido por` preenchido. |
| `Substituído por ADR-NNNN` | Um ADR novo (com `Substitui: ADR-XXXX`) tomou o lugar; o antigo recebe `Status: Substituído por ADR-NNNN`. O check rejeita referência inexistente ou autossubstituição. |
| `Descontinuado` | A decisão deixou de valer sem substituta. |
| `Rejeitado` | Foi proposto e o time decidiu não adotar; fica para não repetir a discussão. |

**Registrar uma rejeição:** use o mesmo protocolo do aceite (abaixo, em "Numeração sem colisão"), com `Status: Rejeitado`: número definitivo no nome e no título, `Decidido por` com quem rejeitou (risco alto: o owner), `PR` com a URL e linha no índice que diga que foi rejeitado. O PR precisa ser mergeado só com o ADR, sem o código da proposta; fechado sem merge, a decisão não fica no histórico. `proposto-*.md` com `Status: Rejeitado` reprova no check.

**Risco alto** exige o owner como aprovador, registrado em `Decidido por` (ex.: `Owner (Maria)`): dinheiro, autenticação, credencial, dados de vários clientes, schema ou migração, dependência nova de produção. O script falha se `Risco: alto`, `Aceito` e `Decidido por` sem "owner".

## Segurança e LGPD (obrigatória)

Sete itens, todos preenchidos: ameaças e abuso; controle de acesso e IDOR; isolamento entre clientes (multi-tenant); segredos e credenciais; dados pessoais (LGPD); validação de entrada; o que vai para log. "não se aplica: <motivo>" é válido, e o motivo é obrigatório. Em branco ou `{{...}}` o check reprova.

## Campos e compatibilidade

- `Substitui` é **opcional**: ausente vale "nenhum" (ADRs do formato anterior seguem válidos); presente, é validado (`nenhum` ou `ADR-NNNN` existente, sem autorreferência).
- Comentário HTML (`<!--` ou `-->`) numa linha de campo ou de item de Segurança é **erro** (o check falha fechado); ponha observações em linha separada, que é ignorada.

## Reavaliação

`Data de reavaliação` é obrigatória (padrão: 6 meses; decisão volátil, menos). Na data, `adr due` lista o ADR e `adr review <n>` preenche **Resultado**: a decisão se confirmou? o que mudou? Resultado, reavaliação e o vínculo `Substituído por` são as únicas edições permitidas num ADR Aceito, além do status `Substituído por`/`Descontinuado`.

## Numeração sem colisão

Protocolo **obrigatório**, vale com ou sem CI:

- Dois PRs abertos nunca disputam número: o PR carrega `proposto-<slug>.md` (título `ADR-????`).
- No merge, **quem mergeia** (o bot de release ou o dev) faz o aceite, **um ADR por vez**: (1) atualiza a branch com o destino; (2) atribui o número definitivo, o próximo livre (`check-adr.sh --proximo`, que conta o legado), 4 dígitos, nunca reutilizado; (3) roda `check-adr.sh --estrito` **na árvore resultante**; (4) só então mergeia. Se o destino recebeu outro ADR depois do passo 1, repete tudo.
- O modo `--estrito` rejeita provisório, ADR numerado ainda `Proposto` e `Decidido por`/`PR` pendentes; estados históricos válidos (Aceito, Substituído, Descontinuado, Rejeitado) passam.
- O índice só ganha a linha no aceite, o que evita conflito de merge no `README.md`.
- Opcional: hook local `templates/pre-push-adr.sh` (instalado só se não existir nenhum pre-push; instalação em `README.md`) (estrito ao empurrar para main/master) e, para quem tem Actions, `templates/ci-check-adr.yml` (estrito na main e em PR com o rótulo `adr-pronto`; o checkout de PR já é a árvore mesclada). Ambos são rede de proteção; o protocolo acima é o que impede a colisão.
- A main nunca deve ter `proposto-*.md`.

## Migração de repositório fora do padrão

Exemplo: um repositório com ADRs `001`..`012` (3 dígitos), **dois ADRs 003**, status em português variado ("Aceita", "Aceita (hotfix)", "Proposta") e campos em formato próprio. Regra: **não renumerar, não reescrever, não mover**. Só registrar.

1. Instale o material no repo (veja `README.md` da skill): `scripts/check-adr.sh`, guia, modelo e checklist de PR; Actions e hook são opcionais.
2. Liste o que já existe como legado, uma única vez, antes de criar ADR no padrão novo:
   `(cd docs/adr && [ ! -e LEGADO ] && ls *.md | grep -vE '^(README\.md|_.*)$' > LEGADO)` (subshell: não troca o diretório do passo seguinte). O guia e o modelo (`_*.md`) ficam de fora. Se `LEGADO` já existe, o comando não faz nada: acrescente à mão só o arquivo antigo que faltar, para não perder os números da segunda coluna nem isentar ADR novo.
3. Nome de legado que não começa por dígitos (ex.: `adr-007.md`) precisa do número numa segunda coluna do `LEGADO` (inteiro de 1 a 9999): `adr-007.md 7`. Nome numerado não leva coluna (o número do nome manda). `LEGADO` é validado inteiro antes de qualquer modo, inclusive `--proximo` e `--vencidos`: coluna ausente ou inválida, arquivo repetido ou inexistente é erro, para o próximo número livre contar esse ADR e não o repetir. O arquivo não é renomeado.
4. Rode `scripts/check-adr.sh docs/adr`. Legado só precisa constar no índice: o que o script apontar ("legado fora do índice") você adiciona ao `README.md`, colando a linha que a mensagem de erro mostra (formato em "Limites conhecidos"). Nesse exemplo, um dos ADRs 003 estava fora do índice; o índice passou a listar os dois, distintos pelo nome do arquivo.
5. Para citar um ADR legado, use o nome do arquivo (`003-ttl-logs.md`), não só o número, enquanto houver ambiguidade.
6. Novos ADRs seguem o padrão: o próximo número livre conta o legado (no exemplo, `0013`).

ADR que o time quiser promover ao padrão novo: abra um ADR que o substitui. O arquivo legado nunca é editado, nem para o status: o ADR novo leva `Substitui: ADR-<número do legado>` e cita o nome do arquivo antigo no Contexto, e a linha do legado no índice ganha "substituído por ADR-NNNN".

## Limites conhecidos

- O índice tem formato fixo de linha: um ADR por linha, com o link como primeiro conteúdo do item de lista (`- [Texto](arquivo.md) — frase`, também com `*`) ou da primeira célula da tabela (`| [Texto](arquivo.md) | ... |`). O texto não leva colchete nem crase; o destino é o nome exato do arquivo, sem `./`, âncora ou título (com espaço no nome, `<arquivo antigo.md>`). Link em outra posição, segundo link na linha e linha recuada com tab ou quatro espaços não contam.
- Comentário HTML e cerca de código (linha que começa com três ou mais crases ou tis) no índice são erro em todos os modos: tire-os do índice.
- O check lê a linha, não o Markdown renderizado: uma linha no formato conta mesmo dentro de um bloco HTML, como `<pre>`.
- `não se aplica:` exige um motivo com ao menos três letras.
- Legados diferentes podem repetir número (histórico); cite-os pelo nome do arquivo.
- Seção (`## Contexto` e as demais) preenchida só com comentário HTML passa no check: confira na revisão do PR.
- `Substitui` e `Substituído por` com número repetido no legado passam sem dizer qual dos arquivos é; cite o nome do arquivo no texto do ADR novo.
- O hook opcional de pre-push valida a árvore em checkout, não a referência enviada: em `git push origin outra-branch:main`, faça antes o checkout de `outra-branch` e rode `check-adr.sh --estrito`.
- Dois PRs podem validar o mesmo número antes do merge; o check estrito na main (CI opcional) ou o próximo aceite acusa. Correção: renumerar o ADR que entrou por último.

## CI em qualquer repo

Copie `scripts/check-adr.sh` (e, opcionalmente, `templates/ci-check-adr.yml` e `templates/pre-push-adr.sh`). O script é bash puro (macOS e Linux), só leitura, sem dependências. Aceita caminhos com espaço, arquivos CRLF e ignora `README.md` e `_*.md`. Saída `ERRO <arquivo>: <motivo>` e código 1. Adicione `templates/pr-checklist.md` ao template de PR.

## Slugs e rascunhos

- Slug: minúsculo, hífen, ≤ 40 caracteres, sem artigos, verbo no infinitivo quando possível.
- Rascunho local: `AAAA-MM-DD-<slug>` (sufixo `-2` se repetir no dia). Só apoio pessoal; o ClickUp manda.
- Várias decisões no mesmo trabalho: um ADR por decisão.

## Heurísticas do `init`

Stack, na ordem, parando no primeiro acerto: `package.json`, `pyproject.toml`/`requirements.txt`, `go.mod`, `Cargo.toml`, `pom.xml`/`build.gradle`. Só o topo; não recurse em `src/`. Pastas a citar: `src/ app/ pages/ components/ api/ lib/ tests/ docs/ scripts/ public/ frontend/ backend/`. Ignore `node_modules/ dist/ .git/ .next/`.

## Erros a evitar

- Ler o repo inteiro para escrever o baseline: ele é um mapa de superfície.
- Aceitar ADR sem Segurança e LGPD "porque é só refactor": escreva `não se aplica: <motivo>`.
- Rodar `adr new` só porque o usuário falou de trabalho; espere pedido ou sinal forte.
- Gerar ADR sem sugerir próximos passos quando as consequências implicam mais trabalho.
