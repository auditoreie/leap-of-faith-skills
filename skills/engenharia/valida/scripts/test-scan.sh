#!/usr/bin/env bash
# test-scan.sh — testa regras do scan.sh num repositório temporário.
#
# Uso: ./test-scan.sh      (exit 0 = tudo passou)

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

SCAN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scan.sh"
TMP="$(mktemp -d)"
AUX="$(mktemp -d)"   # fora do repositório de teste
trap 'rm -rf "$TMP" "$AUX"' EXIT

# Nenhum teste lê a lista real da máquina: HOME e VALIDA_NOMES apontam para o temporário.
export HOME="$AUX/home"
export VALIDA_NOMES="$AUX/nomes.txt"
mkdir -p "$HOME" "$AUX/bin"
printf 'acme\n' > "$VALIDA_NOMES"

fails=0
out=""
status=0

mkdir -p "$TMP/skills/engenharia/valida/scripts"
cp "$SCAN" "$(dirname "$SCAN")/comandos-nativos.txt" "$TMP/skills/engenharia/valida/scripts/"
cd "$TMP" || exit 3
git init -q
git symbolic-ref HEAD refs/heads/main

commit() {
  git add -A
  git -c user.name=teste -c user.email=teste@exemplo.com -c commit.gpgsign=false \
      -c core.hooksPath=/dev/null commit -qm "$1"
}

# skill <nome> <linhas de frontmatter da descrição> [corpo]
skill() {
  mkdir -p "skills/engenharia/$1"
  printf -- '---\nname: %s\n%s\n---\n\n# %s\n\nToken discipline. Safe-mode.\n%s\n' \
    "$1" "$2" "$1" "${3:-}" > "skills/engenharia/$1/SKILL.md"
}

repete() { local i s=""; for ((i = 0; i < $2; i++)); do s="$s$1"; done; printf '%s' "$s"; }

# "Use " + " NÃO use." somam 13 caracteres; o miolo completa o total pedido.
desc_de() { printf 'Use %s NÃO use.' "$(repete "${2:-a}" $(($1 - 13)))"; }

roda() { out="$(bash skills/engenharia/valida/scripts/scan.sh "$@" 2>&1)"; status=$?; }

# espera <caso> <exit> <trecho esperado na saída>
espera() {
  if [[ "$status" -eq "$2" && "$out" == *"$3"* ]]; then
    echo "ok    $1"
  else
    echo "FALHA $1 (exit $status, esperado $2 com '$3')"
    printf '%s\n' "$out" | sed 's/^/      /'
    fails=$((fails + 1))
  fi
}

skill antiga "description: $(desc_de 500)"
skill bloco "$(printf 'description: >-\n  Investiga um erro\n  em várias linhas.')"
commit base
git checkout -q -b mudanca

skill antiga "description: $(desc_de 500)" "Corpo novo."
skill bloco "$(printf 'description: >-\n  Investiga um erro\n  em várias linhas.')" "Corpo novo."
roda skills/engenharia/antiga
espera "longa sem mudança só avisa" 0 "igual à da base"
roda skills/engenharia/bloco
espera "antiga em >- sem mudança só avisa" 0 "igual à da base"

roda "$TMP/skills/engenharia/antiga/SKILL.md"
espera "catraca vale com caminho absoluto, como no pre-commit" 0 "igual à da base"

skill antiga "description: $(desc_de 501)"
roda skills/engenharia/antiga
espera "longa alterada bloqueia" 1 "501 caracteres, acima do limite de 400"
git checkout -q -- skills

# nova <caso> <exit> <trecho esperado> <linhas de frontmatter>
nova() {
  skill nova "$4"
  roda skills/engenharia/nova
  espera "$1" "$2" "$3"
}

nova "longa nova bloqueia e ensina a forma" 1 "Forma esperada" "description: $(desc_de 401)"
nova "400 caracteres acentuados passam (acento conta 1)" 0 "0 bloqueio(s), 0 ressalva(s)" "description: $(desc_de 400 é)"
nova "401 caracteres acentuados bloqueiam" 1 "401 caracteres" "description: $(desc_de 401 é)"
nova "vazia com aspas duplas bloqueia" 1 "fora do formato" 'description: ""'
nova "vazia com aspas simples bloqueia" 1 "fora do formato" "description: ''"
nova "bloco sem texto bloqueia" 1 "fora do formato" "description: >-"
nova "aspas com comentário bloqueia pelo formato" 1 "fora do formato" "description: \"$(desc_de 100)\" # nota"
nova "comentário no fim da linha bloqueia" 1 "fora do formato" "description: $(desc_de 100) # nota"
nova "comentário indentado abaixo não conta" 0 "0 bloqueio(s)" "$(printf 'description: %s\n  # nota' "$(desc_de 400)")"
nova "': ' sem aspas bloqueia" 1 "fora do formato" "description: Use para testar: sem aspas. NÃO use para nada."
nova "texto continuado na linha de baixo bloqueia" 1 "fora do formato" "$(printf 'description: %s\n  e mais.' "$(desc_de 100)")"
nova "when_to_use soma" 1 "401 caracteres" "$(printf 'description: %s\nwhen_to_use: %s' "$(desc_de 300)" "$(repete c 101)")"
nova "when_to_use fora do formato bloqueia" 1 "fora do formato" "$(printf 'description: %s\nwhen_to_use: >-' "$(desc_de 100)")"
nova "sem 'Use ' bloqueia" 1 "não começa com 'Use '" "description: Investiga um erro. NÃO use para revisão."
nova "sem 'NÃO use' bloqueia" 1 "não traz 'NÃO use'" "description: Use quando algo quebrar."
nova "descrição boa passa" 0 "VEREDICTO: APROVADO" "description: Use quando algo quebrar, antes de corrigir. NÃO use para revisão (isso é /review)."

boa="description: Use quando algo quebrar. NÃO use para revisão."
pii() { skill nova "$boa" "$1"; roda skills/engenharia/nova; espera "$2" "$3" "$4"; }
pii "Documento 000.000.000-00" "CPF bloqueia" 1 "CPF (começa com"
pii "Empresa 00.000.000/0000-00" "CNPJ bloqueia" 1 "CNPJ (começa com"
pii "Fone +55 11 90000-0000" "telefone só avisa" 0 "Telefone com DDI — confirme"
pii "Cartão 4000 0000 0000 0000" "cartão só avisa" 0 "Possível número de cartão — confirme"

# nome <nome> <exit> <trecho esperado> <caso>
nome() { skill "$1" "$boa"; roda "skills/engenharia/$1"; espera "$4" "$2" "$3"; rm -rf "skills/engenharia/$1"; }
nome roda-teste 1 "fora do padrão" "nome com hífen bloqueia"
nome orçamento 1 "fora do padrão" "nome com acento bloqueia"
nome Juiz 1 "fora do padrão" "nome com maiúscula bloqueia"
nome "duas palavras" 1 "fora do padrão" "nome com duas palavras bloqueia"
nome review 1 "comando nativo" "nome igual a comando nativo bloqueia"
nome onboarding 1 "comando nativo" "nome igual a apelido nativo bloqueia"
nome frontend-designer 1 "fora do padrão" "exceção vale só para o nome exato"
nome frontend-design 0 "0 bloqueio(s)" "frontend-design passa"
nome juiz 0 "0 bloqueio(s)" "nome de uma palavra passa"

mkdir -p skills/engenharia/ok
printf -- '---\n%s\n---\n\nname: ok\nToken discipline. Safe-mode.\n' "$boa" > skills/engenharia/ok/SKILL.md
roda skills/engenharia/ok
espera "name só no corpo não vale" 1 "campo 'name' ausente"

printf -- '---\nname: ok\n---\n\n%s\nToken discipline. Safe-mode.\n' "$boa" > skills/engenharia/ok/SKILL.md
roda skills/engenharia/ok
espera "description só no corpo não vale" 1 "campo 'description' ausente"

# --- nome de cliente ---------------------------------------------------------

# Nomes inventados. A lista traz CRLF, comentário, linha vazia e pontas com espaço.
printf '# lista de teste\r\n\r\n   \r\n  acme  \r\ncliente exemplo\r\nbeta.io\r\nz+x (br)[1]*\r\nÉxemplar\r\n' > "$VALIDA_NOMES"
git checkout -q -- skills
git clean -qfd

# nao_mostra <caso> <trecho que não pode aparecer>
nao_mostra() {
  if printf '%s' "$out" | grep -qiF -- "$2"; then
    echo "FALHA $1 (a saída mostrou '$2')"; fails=$((fails + 1))
  else
    echo "ok    $1"
  fi
}

mkdir -p docs
# conteudo <caso> <exit> <trecho> <linha do arquivo>
conteudo() { printf 'primeira\n%s\n' "$4" > docs/nota.md; roda docs/nota.md; espera "$1" "$2" "$3"; }
achou="docs/nota.md:2 — nome de cliente da sua lista"
conteudo "nome no conteúdo bloqueia com arquivo e linha" 1 "$achou" "um texto da acme aqui"
nao_mostra "bloqueio não mostra o nome nem a linha" "acme"
nao_mostra "bloqueio não mostra o resto da linha" "um texto"
espera "bloqueio manda trocar por placeholder" 1 "placeholder"
conteudo "maiúscula casa" 1 "$achou" "ACME"
conteudo "colado em código de task casa" 1 "$achou" "ver ACMEX-12"
conteudo "colado em domínio casa" 1 "$achou" "https://hotelacme.com"
conteudo "espaço vale por espaço" 1 "$achou" "Cliente Exemplo"
conteudo "espaço vale por hífen" 1 "$achou" "cliente-exemplo"
conteudo "espaço vale por ponto" 1 "$achou" "cliente.exemplo"
conteudo "espaço vale por sublinhado" 1 "$achou" "cliente_exemplo"
conteudo "espaço vale por nada" 1 "$achou" "clienteexemplo"
conteudo "ponto literal casa com ponto" 1 "$achou" "www.beta.io"
conteudo "ponto não casa com outra letra" 0 "0 bloqueio(s), 0 ressalva(s)" "betaXio"
conteudo "caractere especial de regex é literal" 1 "$achou" "da Z+X (BR)[1]* aqui"
conteudo "caractere especial não vira regex" 0 "0 bloqueio(s), 0 ressalva(s)" "zzx br1"
conteudo "nome com acento casa" 1 "$achou" "o Éxemplar"
conteudo "acento casa em maiúscula" 1 "$achou" "o ÉXEMPLAR"
printf 'primeira\no éxemplar\n' > docs/nota.md
out="$(LC_ALL=C bash skills/engenharia/valida/scripts/scan.sh docs/nota.md 2>&1)"; status=$?
espera "acento casa com o locale em C" 1 "$achou"
conteudo "linha vazia e comentário da lista não casam" 0 "VEREDICTO: APROVADO — nenhum" "lista de teste"
conteudo "scan-ignore não libera nome de cliente" 1 "$achou" "acme <!-- scan-ignore -->"
conteudo "scan-ignore continua valendo nas outras regras" 0 "0 bloqueio(s), 0 ressalva(s)" "000.000.000-00 scan-ignore"
printf 'acme \xff\n' > docs/nota.md; roda docs/nota.md
espera "byte inválido em UTF-8 não esconde o nome" 1 "docs/nota.md:1 — nome de cliente"

# byte inválido antes do trecho não pode esconder nada
byte() { printf "$2" > "$AUX/corpo.md"; roda --texto "$AUX/corpo.md"; espera "$1" 1 "$3"; }
byte "byte inválido antes do nome" 'ok \xff acme\n' "texto:1 — nome de cliente"
byte "byte inválido antes do nome acentuado em maiúscula" 'ok \xff ÉXEMPLAR\n' "texto:1 — nome de cliente"
byte "byte inválido antes do CPF" 'ok \xff 000.000.000-00\n' "texto:1 — CPF"
printf 'ok \xff +55 11 90000-0000\n' > "$AUX/corpo.md"; roda --texto "$AUX/corpo.md"
espera "byte inválido antes de uma ressalva" 0 "Telefone com DDI"
printf 'ok \xff 000.000.000-00\n' > docs/nota.md; roda docs/nota.md
espera "byte inválido antes do CPF em arquivo" 1 "CPF (começa com"
printf 'ok \xff git reset --hard\n' > docs/nota.md; roda docs/nota.md
espera "byte inválido antes de comando perigoso" 0 "Reset destrutivo"

mkdir -p docs/acme-api
printf 'texto limpo\n' > docs/acme-api/ACME.md
roda docs/acme-api
espera "nome no caminho bloqueia" 1 "nome de cliente da sua lista no caminho"
nao_mostra "caminho sai mascarado" "acme"
roda
espera "nome no caminho bloqueia no modo diff" 1 "no caminho"
roda "$TMP/docs/acme-api/ACME.md"
espera "nome no caminho bloqueia com caminho absoluto (pre-commit)" 1 "no caminho"
printf 'DB=1\n' > docs/acme-api/.env
roda docs/acme-api
nao_mostra "outra regra não vaza o nome do caminho" "acme"
rm -rf docs/acme-api
printf 'texto\n' > docs/éxemplar.md; rm docs/nota.md
roda
espera "nome acentuado no caminho bloqueia no modo diff" 1 "no caminho"
rm -rf docs

printf 'da acme\n' >> skills/engenharia/valida/scripts/comandos-nativos.txt
roda skills/engenharia/valida
espera "arquivo da própria valida é conferido" 1 "comandos-nativos.txt:"
git checkout -q -- skills

# --- sem lista ---------------------------------------------------------------

mkdir -p docs; printf 'acme\n' > docs/nota.md
sem() { espera "$1" 0 "nome de cliente não foi conferido"; espera "$1: veredicto com ressalva" 0 "APROVADO COM RESSALVAS"; }
VALIDA_NOMES="$AUX/nao-existe.txt" roda docs/nota.md
sem "lista ausente"
espera "ressalva diz o caminho esperado" 0 "$AUX/nao-existe.txt"
printf '# só comentário\n\n   \n' > "$AUX/vazia.txt"
VALIDA_NOMES="$AUX/vazia.txt" roda docs/nota.md
sem "lista só com comentário"
: > "$AUX/vazia.txt"
VALIDA_NOMES="$AUX/vazia.txt" roda docs/nota.md
sem "lista vazia"
cp "$VALIDA_NOMES" "$AUX/trancada.txt"; chmod 000 "$AUX/trancada.txt"
VALIDA_NOMES="$AUX/trancada.txt" roda docs/nota.md
espera "lista sem permissão sai com 3" 3 "não dá para ler"
VALIDA_NOMES="$AUX/trancada.txt" roda --texto docs/nota.md
espera "lista sem permissão sai com 3 no --texto" 3 "não dá para ler"
chmod 600 "$AUX/trancada.txt"
VALIDA_NOMES="$AUX" roda docs/nota.md
espera "lista que é pasta sai com 3" 3 "não dá para ler"
ln -s "$AUX/sumiu" "$AUX/link-quebrado"
VALIDA_NOMES="$AUX/link-quebrado" roda docs/nota.md
espera "lista que é link quebrado sai com 3" 3 "não dá para ler"
out="$(env -u VALIDA_NOMES bash skills/engenharia/valida/scripts/scan.sh docs/nota.md 2>&1)"; status=$?
sem "sem variável e sem arquivo padrão"
mkdir -p "$HOME/.config/valida"; printf 'acme\n' > "$HOME/.config/valida/nomes.txt"
out="$(env -u VALIDA_NOMES bash skills/engenharia/valida/scripts/scan.sh docs/nota.md 2>&1)"; status=$?
espera "sem variável usa o caminho padrão" 1 "nome de cliente da sua lista"
rm -rf "$HOME/.config" docs

# --- --texto -----------------------------------------------------------------

printf 'Corrige o login\nda Acme hoje\n' > "$AUX/corpo.md"
roda --texto "$AUX/corpo.md"
espera "--texto com arquivo acha o nome e a linha" 1 "texto:2 — nome de cliente"
nao_mostra "--texto não mostra o nome" "acme"
out="$(printf 'ok\ncliente-exemplo\n' | bash skills/engenharia/valida/scripts/scan.sh --texto - 2>&1)"; status=$?
espera "--texto com entrada padrão" 1 "texto:2 — nome de cliente"
printf 'token ghp_%s\n' "$(repete a 36)" > "$AUX/corpo.md"
roda --texto "$AUX/corpo.md"
espera "--texto com credencial bloqueia" 1 "Token do GitHub"
printf 'CPF 000.000.000-00\nCNPJ 00.000.000/0000-00\n' > "$AUX/corpo.md"
roda --texto "$AUX/corpo.md"
espera "--texto com CPF" 1 "texto:1 — CPF"
espera "--texto com CNPJ" 1 "texto:2 — CNPJ"
printf 'fone +55 11 90000-0000\n' > "$AUX/corpo.md"
roda --texto "$AUX/corpo.md"
espera "--texto traz as ressalvas de conteúdo" 0 "Telefone com DDI"
printf 'sem git push --force aqui, nem rm -rf x\n' > "$AUX/corpo.md"
roda --texto "$AUX/corpo.md"
espera "--texto não aplica comando destrutivo" 0 "0 bloqueio(s), 0 ressalva(s)"
VALIDA_NOMES="$AUX/nao-existe.txt" roda --texto "$AUX/corpo.md"
sem "--texto sem lista"
cp "$AUX/corpo.md" "$TMP/relativo.md"
roda --texto relativo.md
espera "--texto com caminho relativo" 0 "0 bloqueio(s)"
rm "$TMP/relativo.md"

# --- --pr --------------------------------------------------------------------

cat > "$AUX/bin/gh" <<'GH'
#!/usr/bin/env bash
[[ "${FAKE_FAIL:-}" && "$*" == *"$FAKE_FAIL"* ]] && { echo "gh: falhou" >&2; exit 1; }
case "$*" in
  *"--json title"*)       printf '%s\n' "${FAKE_TITLE-titulo limpo}" ;;
  *"--json body"*)        printf '%s\n' "${FAKE_BODY-corpo limpo}" ;;
  *"--json headRefName"*) printf '%s\n' "${FAKE_BRANCH-branch-limpa}" ;;
  api*"--jq .commits")     printf '%s\n' "${FAKE_TOTAL-1}" ;;
  api*/commits*)          printf '%s\n' "${FAKE_COMMITS-feat: commit limpo}" ;;
  *) exit 1 ;;
esac
GH
chmod +x "$AUX/bin/gh"
PATH_REAL="$PATH"; PATH="$AUX/bin:$PATH"

roda --pr 7
espera "--pr limpo passa" 0 "VEREDICTO: APROVADO — nenhum"
FAKE_TITLE="ajuste na acme" roda --pr 7
espera "--pr acha no título" 1 "título:1 — nome de cliente"
FAKE_BODY=$'linha\nda acme' roda --pr 7
espera "--pr acha na descrição" 1 "descrição:2 — nome de cliente"
FAKE_BRANCH="fix/acme-login" roda --pr 7
espera "--pr acha no nome da branch" 1 "nome da branch:1 — nome de cliente"
nao_mostra "--pr não mostra o nome" "acme"
FAKE_COMMITS=$'feat: um\nfix: acme' roda --pr 7
espera "--pr acha nas mensagens de commit" 1 "mensagens de commit:2 — nome de cliente"
for parte in "json title" "json body" "json headRefName" "/commits"; do
  FAKE_FAIL="$parte" roda --pr 7
  espera "--pr com gh falhando ($parte)" 3 "não consegui ler"
  nao_mostra "falha de leitura não aprova ($parte)" "APROVADO"
done
FAKE_TOTAL=251 roda --pr 7
espera "--pr com mais commits do que a API lista não aprova" 3 "mais de 250 commits"
FAKE_TOTAL=250 roda --pr 7
espera "--pr com 250 commits é conferido" 0 "0 bloqueio(s)"
roda --texto "$AUX/acme-ausente.md"
espera "erro de leitura do --texto sai com 3" 3 "Não consegui ler"
nao_mostra "erro de leitura não mostra o nome do caminho" "acme"
printf 'CPF 000.000.000-00 \xff\n' > "$AUX/corpo.md"
roda --texto "$AUX/corpo.md"
espera "byte inválido não esconde o CPF" 1 "texto:1 — CPF"
for total in "" null abc 99999999999999999999 18446744073709551617; do
  FAKE_TOTAL="$total" roda --pr 7
  espera "--pr com total de commits '$total'" 3 "Erro:"
  nao_mostra "total '$total' não aprova" "APROVADO"
done
# parada inesperada no meio do script (variável não definida) nunca sai com 0
sed 's/^# --- alvo .*/: "$NAO_EXISTE"/' skills/engenharia/valida/scripts/scan.sh > skills/engenharia/valida/scripts/quebrado.sh
out="$(bash skills/engenharia/valida/scripts/quebrado.sh skills 2>&1)"; status=$?
espera "parada inesperada sai com 3" 3 "NAO_EXISTE"
out="$(bash skills/engenharia/valida/scripts/quebrado.sh --pr 7 2>&1)"; status=$?
espera "parada inesperada com pasta temporária sai com 3" 3 "NAO_EXISTE"
rm skills/engenharia/valida/scripts/quebrado.sh
mkdir -p "$AUX/semgh"
for c in bash dirname basename cat mktemp rm tr; do ln -s "$(command -v "$c")" "$AUX/semgh/$c"; done
out="$(PATH="$AUX/semgh" bash skills/engenharia/valida/scripts/scan.sh --pr 7 2>&1)"; status=$?
espera "--pr sem gh" 3 "gh não encontrado"

# uso errado
roda --pr;                 espera "--pr sem número" 3 "Uso:"
roda --pr abc;             espera "--pr com texto" 3 "Uso:"
roda --pr 7 extra;         espera "--pr com sobra" 3 "Uso:"
roda --texto;              espera "--texto sem alvo" 3 "Uso:"
roda --texto a b;          espera "--texto com sobra" 3 "Uso:"
roda --texto nao-existe;   espera "--texto com arquivo inexistente" 3 "Não consegui ler"
roda --outra;              espera "opção desconhecida" 3 "Uso:"
roda skills --texto x;     espera "opção no meio dos caminhos" 3 "Caminho inexistente"
out="$(printf '' | bash skills/engenharia/valida/scripts/scan.sh --texto - 2>&1)"; status=$?
espera "--texto vazio não aprova" 3 "vazio"
PATH="$PATH_REAL"

# --- pre-commit --------------------------------------------------------------
# Repositório próprio, com o hook de verdade ligado.

printf 'acme\n' > "$VALIDA_NOMES"
H="$AUX/hook"
mkdir -p "$H/.githooks" "$H/skills/engenharia/valida/scripts" "$H/docs"
cp "$SCAN" "$(dirname "$SCAN")/comandos-nativos.txt" "$H/skills/engenharia/valida/scripts/"
cp "$(dirname "$SCAN")/../../../../.githooks/pre-commit" "$H/.githooks/"
cd "$H" || exit 3
git init -q
git symbolic-ref HEAD refs/heads/main
git config user.name teste; git config user.email teste@exemplo.com; git config commit.gpgsign false
skill antiga "description: $(desc_de 500)"
echo "texto limpo" > docs/base.md
commit base
git config core.hooksPath .githooks
git checkout -q -b mudanca
base="$(git rev-parse HEAD)"

limpo() { git reset -q --hard "$base"; git clean -qfd; }
tenta() { out="$(git commit -m teste "$@" 2>&1)"; status=$?; }
nome_hook="nome de cliente da sua lista"

echo "da acme" > docs/t.md; git add docs/t.md; echo "texto limpo" > docs/t.md; tenta
espera "hook: nome no stage e disco limpo aborta" 1 "docs/t.md:1 — $nome_hook"; limpo

echo "texto limpo" > docs/t.md; git add docs/t.md; echo "da acme" > docs/t.md; tenta
espera "hook: nome só no disco passa" 0 "0 bloqueio(s)"; limpo

echo "da acme" > docs/t.md; git add docs/t.md; rm docs/t.md; tenta
espera "hook: arquivo em stage apagado do disco é conferido" 1 "docs/t.md:1 — $nome_hook"; limpo

echo "da acme" > docs/é.md; git add docs; tenta
espera "hook: acento no caminho é conferido" 1 "docs/é.md:1 — $nome_hook"; limpo

echo "texto limpo" > "docs/com espaço.md"; git add docs; tenta
espera "hook: espaço no caminho passa" 0 "0 bloqueio(s)"; limpo

echo "da acme" >> docs/base.md; tenta -a
espera "hook: commit -a com nome aborta" 1 "docs/base.md:2 — $nome_hook"; limpo

ln -s ../acme/pasta docs/atalho; git add docs; tenta
espera "hook: nome no destino de um link aborta" 1 "docs/atalho:1 — $nome_hook"; limpo

echo "CPF 000.000.000-00" > docs/t.md; git add docs; echo ok > docs/t.md; tenta
espera "hook: CPF só no stage aborta" 1 "docs/t.md:1 — CPF"; limpo

skill antiga "description: $(desc_de 500)" "Corpo novo."; git add skills; tenta
espera "hook: descrição longa igual à da base é só ressalva" 0 "igual à da base"; limpo

git rm -q docs/base.md; tenta
espera "hook: commit que só apaga passa" 0 ""; limpo

git worktree add -q "$AUX/wt" -b outra >/dev/null 2>&1
cd "$AUX/wt" || exit 3
echo "da acme" > docs/t.md; git add docs/t.md; echo ok > docs/t.md; tenta
espera "hook: worktree com nome no stage aborta" 1 "docs/t.md:1 — $nome_hook"
git reset -q --hard; skill antiga "description: $(desc_de 500)" "Outro corpo."; git add skills; tenta
espera "hook: na worktree a base continua valendo" 0 "igual à da base"
cd "$TMP" || exit 3

# --- lista de arquivos: cada caminho é conferido ou o script para com 3 ---------

# repo_novo <pasta>: repositório com o scanner e o hook, base na main e branch 'mudanca'
repo_novo() {
  mkdir -p "$1/.githooks" "$1/skills/engenharia/valida/scripts" "$1/docs"
  cp "$SCAN" "$(dirname "$SCAN")/comandos-nativos.txt" "$1/skills/engenharia/valida/scripts/"
  cp "$(dirname "$SCAN")/../../../../.githooks/pre-commit" "$1/.githooks/"
  cd "$1" || exit 3
  git init -q
  git symbolic-ref HEAD refs/heads/main
  git config user.name teste; git config user.email teste@exemplo.com; git config commit.gpgsign false
  echo "texto limpo" > docs/base.md
  commit base
  git checkout -q -b mudanca
  base="$(git rev-parse HEAD)"
}
repo_novo "$AUX/lista"
volta() { git config core.hooksPath /dev/null; git reset -q --hard "$base"; git clean -qfd; mkdir -p docs; }

for caso in 'aspas:docs/a"b.md' 'barra invertida:docs/a\b.md' $'quebra de linha:docs/a\nb.md'; do
  rotulo="${caso%%:*}"; arq="${caso#*:}"
  saida=1; trecho="nome de cliente da sua lista"
  [[ "$rotulo" == "quebra de linha" ]] && { saida=3; trecho="quebra de linha no nome"; }
  volta; echo "da acme" > "$arq"; commit x
  roda;        espera "$rotulo: diff contra a main" "$saida" "$trecho"
  roda docs;   espera "$rotulo: pasta" "$saida" "$trecho"
  [[ "$saida" == 3 ]] && espera "$rotulo: erro mostra o caminho como foi passado" 3 "no nome de 'docs/"
  roda "$arq"; espera "$rotulo: caminho passado" "$saida" "$trecho"
  volta; echo "da acme" > "$arq"
  roda;        espera "$rotulo: não rastreado" "$saida" "$trecho"
  git add -A; git config core.hooksPath .githooks; tenta
  espera "$rotulo: hook aborta" 1 "$trecho"
done

volta; echo "da acme" > ./-n.md
roda; espera "nome começando com hífen tem o conteúdo conferido" 1 "-n.md:1 — nome de cliente"

volta; rm docs/base.md; commit apaga
roda; espera "arquivo apagado num commit da branch passa" 0 "Nada a validar"
volta; rm docs/base.md
roda; espera "arquivo apagado só no disco passa" 0 "Nada a validar"
volta; echo ok > docs/novo.md; commit x; rm docs/novo.md
roda; espera "arquivo criado na branch e apagado no disco passa" 0 "Nada a validar"
volta
roda; espera "sem mudança nenhuma não há o que validar" 0 "Nada a validar"

volta; ln -s nao-existe docs/solto
roda;      espera "link quebrado no diff para o script" 3 "não consegui abrir"
roda docs; espera "link quebrado na pasta para o script" 3 "não consegui abrir"

volta; mkdir docs/fechada; echo ok > docs/fechada/a.md; chmod 000 docs/fechada
roda docs; espera "pasta que não dá para listar para o script" 3 "não consegui listar"
chmod 700 docs/fechada

volta; printf 'lixo' > "$AUX/indice-ruim"
GIT_INDEX_FILE="$AUX/indice-ruim" roda
espera "listagem do git que falha para o script" 3 "não consegui listar"

volta; git branch -q -m main outra-base
roda; espera "repositório sem main nem master" 3 "não achei a base"
git branch -q -m outra-base main

volta; git config core.hooksPath .githooks
git rm -q skills/engenharia/valida/scripts/scan.sh; echo "da acme" > docs/t.md; git add docs; tenta
espera "hook: sem scanner no stage o commit aborta" 1 "o gate não rodou"
volta
cd "$TMP" || exit 3

# --- chamada pelo atalho instalado (link em ~/.claude/skills) -------------------

printf 'acme\n' > "$VALIDA_NOMES"
repo_novo "$AUX/principal"
git config core.hooksPath /dev/null
P="$(pwd -P)"
git worktree add -q "$AUX/copia" -b na-copia >/dev/null 2>&1
W="$(cd "$AUX/copia" && pwd -P)"
mkdir -p "$AUX/atalho/.claude/skills" "$AUX/fora" "$AUX/alheio/docs"
ln -s "$P/skills/engenharia/valida" "$AUX/atalho/.claude/skills/valida"
git init -q "$AUX/alheio"
ATALHO="$AUX/atalho/.claude/skills/valida/scripts/scan.sh"

# pelo <pasta> <argumentos...>: roda pelo atalho, a partir da pasta
pelo() { local d="$1"; shift; out="$(cd "$d" && bash "$ATALHO" "$@" 2>&1)"; status=$?; }
cat > "$AUX/bin/gh-pasta" <<'GH'
#!/usr/bin/env bash
pwd -P >> "$FAKE_PASTA"
case "$*" in
  *"--jq .commits") echo 1 ;;
  *) echo limpo ;;
esac
GH
chmod +x "$AUX/bin/gh-pasta"; mkdir -p "$AUX/ghp"; ln -s "$AUX/bin/gh-pasta" "$AUX/ghp/gh"

for onde in "principal:$P" "worktree:$W"; do
  rot="${onde%%:*}"; d="${onde#*:}"
  echo "CPF 000.000.000-00" > "$d/docs/$rot.md"
  pelo "$d";                  espera "atalho na $rot, sem argumento" 1 "docs/$rot.md:1 — CPF"
  pelo "$d" docs;             espera "atalho na $rot, com caminho" 1 "docs/$rot.md:1 — CPF"
  : > "$AUX/pasta.log"
  out="$(cd "$d/docs" && PATH="$AUX/ghp:$PATH" FAKE_PASTA="$AUX/pasta.log" bash "$ATALHO" --pr 7 2>&1)"; status=$?
  espera "atalho na $rot, --pr" 0 "VEREDICTO: APROVADO"
  out="$(sort -u "$AUX/pasta.log")"; status=0
  espera "atalho na $rot, o gh roda dentro dela" 0 "$d"
  rm "$d/docs/$rot.md"
done

for fora in "$AUX/fora" "$AUX/alheio"; do
  rot="${fora##*/}"
  pelo "$fora";         espera "atalho $rot, sem argumento" 3 "de dentro do repositório"
  echo "texto" > "$fora/a.md"
  pelo "$fora" a.md;    espera "atalho $rot, com caminho" 3 "de dentro do repositório"
  pelo "$fora" --pr 7;  espera "atalho $rot, --pr" 3 "de dentro do repositório"
  echo "da acme" > "$fora/corpo.md"
  pelo "$fora" --texto corpo.md; espera "atalho $rot, --texto continua funcionando" 1 "texto:1 — nome de cliente"
done

echo "CPF 000.000.000-00" > "$P/docs/t.md"
out="$(cd "$AUX/fora" && bash "$P/skills/engenharia/valida/scripts/scan.sh" 2>&1)"; status=$?
espera "pelo caminho do repositório, de fora dele, como antes" 1 "docs/t.md:1 — CPF"
rm "$P/docs/t.md"

# --- caminho relativo vale a partir de onde a pessoa está -----------------------

mkdir -p "$P/docs/sub"; echo "CPF 000.000.000-00" > "$P/docs/sub/novo.md"
out="$(cd "$P/docs/sub" && bash ../../skills/engenharia/valida/scripts/scan.sh novo.md 2>&1)"; status=$?
espera "caminho relativo de uma subpasta" 1 "docs/sub/novo.md:1 — CPF"
pelo "$P/docs/sub" novo.md; espera "caminho relativo de uma subpasta, pelo atalho" 1 "docs/sub/novo.md:1 — CPF"
pelo "$P/docs/sub" .;       espera "ponto é a pasta atual" 1 "1 arquivo(s)"
pelo "$P/docs" ./-x.md;     espera "caminho que não existe a partir da subpasta" 3 "Caminho inexistente"
rm -r "$P/docs/sub"

# --- clone sem main nem master local --------------------------------------------

for r in main master; do
  repo_novo "$AUX/remoto-$r"
  git config core.hooksPath /dev/null
  git update-ref "refs/remotes/origin/$r" "$base"; git branch -q -D main
  echo "CPF 000.000.000-00" > docs/t.md; commit x
  roda; espera "sem base local, usa origin/$r" 1 "docs/t.md:1 — CPF"
done
cd "$TMP" || exit 3

echo ""
if [[ "$fails" -gt 0 ]]; then
  echo "$fails teste(s) falharam."
  exit 1
fi
echo "Todos os testes passaram."
