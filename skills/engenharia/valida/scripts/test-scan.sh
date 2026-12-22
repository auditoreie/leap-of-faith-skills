#!/usr/bin/env bash
# test-scan.sh — testa regras do scan.sh num repositório temporário.
#
# Uso: ./test-scan.sh      (exit 0 = tudo passou)

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

SCAN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scan.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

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

echo ""
if [[ "$fails" -gt 0 ]]; then
  echo "$fails teste(s) falharam."
  exit 1
fi
echo "Todos os testes passaram."
