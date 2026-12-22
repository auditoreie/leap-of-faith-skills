#!/usr/bin/env bash
# test-scan.sh — testa as regras de descrição do scan.sh num repositório temporário.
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

mkdir -p "$TMP/skills/engenharia/validar-skill/scripts"
cp "$SCAN" "$TMP/skills/engenharia/validar-skill/scripts/scan.sh"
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

roda() { out="$(bash skills/engenharia/validar-skill/scripts/scan.sh "$@" 2>&1)"; status=$?; }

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
commit base
git checkout -q -b mudanca

skill antiga "description: $(desc_de 500)" "Corpo novo."
roda
espera "longa sem mudança só avisa" 0 "igual à da base"

roda "$TMP/skills/engenharia/antiga/SKILL.md"
espera "catraca vale com caminho absoluto, como no pre-commit" 0 "igual à da base"

skill antiga "description: $(desc_de 501)"
roda skills/engenharia/antiga
espera "longa alterada bloqueia" 1 "501 caracteres (limite 400)"
git checkout -q -- skills

skill nova "description: $(desc_de 401)"
roda skills/engenharia/nova
espera "longa nova bloqueia e ensina a forma" 1 "Forma esperada: Use <quando|para|antes de|ao>"

skill nova "description: $(desc_de 400 é)"
roda skills/engenharia/nova
espera "400 caracteres acentuados passam (acento conta 1)" 0 "0 bloqueio(s), 0 ressalva(s)"

skill nova "description: $(desc_de 401 é)"
roda skills/engenharia/nova
espera "401 caracteres acentuados bloqueiam" 1 "401 caracteres"

# 'Use ' + 200 + ' ' + 186 + ' NÃO use.' = 400
skill nova "$(printf 'description: >-\n  Use %s\n  %s NÃO use.' "$(repete a 200)" "$(repete b 186)")"
roda skills/engenharia/nova
espera ">- com 400 passa" 0 "0 bloqueio(s)"

skill nova "$(printf 'description: >-\n  Use %s\n  %s NÃO use.' "$(repete a 200)" "$(repete b 187)")"
roda skills/engenharia/nova
espera ">- medido inteiro" 1 "401 caracteres"

skill nova "description: \"$(desc_de 400)\""
roda skills/engenharia/nova
espera "aspas não contam" 0 "0 bloqueio(s)"

skill nova "$(printf 'description: %s\nwhen_to_use: %s' "$(desc_de 300)" "$(repete c 101)")"
roda skills/engenharia/nova
espera "when_to_use soma" 1 "401 caracteres"

skill nova "description: Investiga um erro. NÃO use para revisão."
roda skills/engenharia/nova
espera "sem 'Use ' bloqueia" 1 "não começa com 'Use '"

skill nova "description: Use quando algo quebrar."
roda skills/engenharia/nova
espera "sem 'NÃO use' bloqueia" 1 "não traz 'NÃO use'"

skill nova "description: Use quando algo quebrar, antes de corrigir. NÃO use para revisão (isso é /review)."
roda skills/engenharia/nova
espera "descrição boa passa" 0 "VEREDICTO: APROVADO"

echo ""
if [[ "$fails" -gt 0 ]]; then
  echo "$fails teste(s) falharam."
  exit 1
fi
echo "Todos os testes passaram."
