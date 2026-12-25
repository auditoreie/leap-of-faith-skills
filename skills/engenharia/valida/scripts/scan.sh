#!/usr/bin/env bash
# scan.sh — varredura de bloqueantes antes de publicar uma skill.
#
# Uso:
#   ./scan.sh                 # audita o diff contra a main
#   ./scan.sh caminho [...]   # audita caminhos específicos (arquivo ou diretório)
#   ./scan.sh --texto <arq|-> # audita um texto solto (descrição de PR antes de publicar)
#   ./scan.sh --pr <N>        # audita título, descrição, branch e commits de um PR aberto
#
# Nomes de cliente: lista local, um por linha, em $VALIDA_NOMES
# (padrão: $HOME/.config/valida/nomes.txt). A lista nunca entra no repositório.
#
# Exit codes: 0 = limpo (pode ter ressalvas) · 1 = bloqueio encontrado · 3 = erro de uso ou de leitura.
#
# NUNCA imprime o valor de um segredo — só arquivo, linha, tipo e um prefixo de 4 chars.
# Compatível com bash 3.2 (macOS) e com o grep BSD/GNU (só ERE, sem -P).

set -uo pipefail

# Saída 0 ou 1 só depois do resumo. Qualquer outra parada vira 3: no bash 3.2, um erro
# do 'set -u' com trap EXIT sairia com 0, que é "aprovado".
done_ok=0
tmp=""
finish() {
  [[ -n "$tmp" ]] && rm -rf "$tmp"
  [[ "$done_ok" -eq 1 ]] || exit 3
}
trap finish EXIT

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
SELF_DIR="skills/engenharia/valida"
# O que passar disso o Claude Code pode cortar na lista de skills:
# https://code.claude.com/docs/en/skills.md#skill-descriptions-are-cut-short
DESC_MAX=400

blocks=0
warns=0
skipped_self=0

red()  { printf '\033[31m%s\033[0m\n' "$1"; }
yell() { printf '\033[33m%s\033[0m\n' "$1"; }
grn()  { printf '\033[32m%s\033[0m\n' "$1"; }

block() { red   "  ⛔ $(mask "$1")"; blocks=$((blocks + 1)); }
warn()  { yell  "  ⚠️  $(mask "$1")"; warns=$((warns + 1)); }

# --- nomes de cliente -------------------------------------------------------

NAMES_RE=""

# Tudo em LC_ALL=C: em locale UTF-8 o grep para no primeiro byte inválido da linha.
# -a: e o GNU grep não suprime a linha que o traz.
name_grep() { LC_ALL=C grep -a -iE "$@"; }

# Em LC_ALL=C o -i só vale para ASCII; cada letra acentuada vira "(é|É)".
ACENTOS='àÀ áÁ âÂ ãÃ äÄ åÅ çÇ èÈ éÉ êÊ ëË ìÌ íÍ îÎ ïÏ ñÑ òÒ óÓ ôÔ õÕ öÖ ùÙ úÚ ûÛ üÜ ýÝ'
acentos_sed() {
  local par min mai minusculas="" grupos="" half
  for par in $ACENTOS; do
    half=$((${#par} / 2))
    min="${par:0:$half}"; mai="${par:$half}"
    minusculas="${minusculas}s/$mai/$min/g;"
    grupos="${grupos}s/$min/($min|$mai)/g;"
  done
  printf '%s%s' "$minusculas" "$grupos"
}

# Esconde os nomes da lista em qualquer mensagem (um caminho de arquivo pode trazê-los).
mask() {
  local s="$1" m
  if [[ -n "$NAMES_RE" ]]; then
    while IFS= read -r m; do
      [[ -n "$m" ]] && s="${s//"$m"/***}"
    done <<< "$(printf '%s\n' "$s" | name_grep -o -- "$NAMES_RE")"
  fi
  printf '%s' "$s"
}

# Monta uma única ERE com todos os nomes, escapados. Linha vazia casaria com tudo.
load_names() {
  local file="$1"
  if [[ -e "$file" || -L "$file" ]]; then
    # lista que existe e não dá para ler não é lista ausente: quem a criou acha que está protegido
    [[ -f "$file" && -r "$file" ]] \
      || { echo "Erro: a lista de nomes existe e não dá para ler (permissão, pasta ou link quebrado): $file" >&2; exit 3; }
    NAMES_RE="$(LC_ALL=C sed -e $'1s/^\xef\xbb\xbf//' -e 's/\r//g' \
        -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' -e '/^#/d' \
        -e 's/[][\\.^$*+?(){}|]/\\&/g' \
        -e "$(acentos_sed)" \
        -e 's/[[:space:]][[:space:]]*/[ ._-]?/g' "$file" | paste -s -d '|' -)" \
      || { echo "Erro: falha ao ler a lista de nomes: $file" >&2; exit 3; }
  fi
  if [[ -z "$NAMES_RE" ]]; then
    warn "nome de cliente não foi conferido: lista ausente ou sem nomes em $file
      Crie o arquivo (fora do repositório), um nome por linha; '#' é comentário. Outro caminho: VALIDA_NOMES."
    return
  fi
  printf 'x\n' | name_grep -q -- "$NAMES_RE"
  [[ $? -ge 2 ]] && { echo "Lista de nomes inválida: $file" >&2; exit 3; }
}

# check_names <arquivo> <rótulo>: um bloqueio por linha que traz um nome da lista.
# Aqui scan-ignore não vale: quem escreve a linha não pode se liberar sozinho.
check_names() {
  local f="$1" shown="$2" hits status num
  [[ -z "$NAMES_RE" ]] && return
  hits="$(name_grep -n -- "$NAMES_RE" "$f")"
  status=$?
  [[ "$status" -ge 2 ]] && { echo "Não consegui ler $(mask "$shown")" >&2; exit 3; }
  while IFS= read -r num; do
    [[ -n "$num" ]] && block "$shown:$num — nome de cliente da sua lista; troque por um placeholder (ex.: provider-1)."
  done <<< "$(printf '%s\n' "$hits" | LC_ALL=C cut -s -d: -f1)"
}

# --- descrição ---------------------------------------------------------------

# Texto cru de um campo do frontmatter (stdin = SKILL.md): a linha da chave e as
# indentadas abaixo dela. Não interpreta YAML.
fm_raw() {
  awk -v key="$1:" '
    { sub(/\r$/, "") }
    /^---[ \t]*$/ { if (NR > 1) exit; next }
    on && !/^([ \t]|$)/ { exit }
    index($0, key) == 1 { on = 1 }
    on'
}

# Imprime o texto de um campo cru. Falha fora do formato aceito: "chave: texto" numa
# linha só, sem aspas em volta, bloco, ': ' ou ' #'.
field_value() {
  printf '%s\n' "$1" | awk '
    NR == 1 {
      if (!sub(/^[a-z_]+:[ \t]+/, "") || $0 == "" || /^["\047>|#]/ || /:([ \t]|$)|[ \t]#/) exit 1
      sub(/[ \t]+$/, ""); print; next
    }
    !/^[ \t]*(#.*)?$/ { exit 1 }'
}

# Conta caracteres, não bytes: descarta os bytes de continuação do UTF-8.
char_count() { printf '%s' "$1" | LC_ALL=C tr -d '\200-\277' | wc -c | tr -d ' '; }

# A catraca compara o texto cru, contra a main e contra o ponto onde a branch saiu
# dela (a main pode ter mudado a descrição depois).
unchanged_in_base() {
  local f="$1" base ref old
  for base in origin/main main origin/master master; do
    git rev-parse --verify -q "$base" >/dev/null 2>&1 && break
  done
  for ref in "$base" $(git merge-base HEAD "$base" 2>/dev/null); do
    old="$(git show "$ref:$f" 2>/dev/null)" || continue
    [[ "$(fm_raw description <<< "$old")$(fm_raw when_to_use <<< "$old")" == "$2" ]] && return 0
  done
  return 1
}

check_description() {
  local f="$1" raw extra desc when="" len problems=""
  raw="$(fm_raw description < "$f")"
  [[ -z "$raw" ]] && return   # ausência já é reportada pela checagem de frontmatter
  extra="$(fm_raw when_to_use < "$f")"

  if desc="$(field_value "$raw")" && { [[ -z "$extra" ]] || when="$(field_value "$extra")"; }; then
    len="$(char_count "$desc$when")"
    [[ "$len" -gt "$DESC_MAX" ]] && problems="$len caracteres, acima do limite de $DESC_MAX; "
    [[ "$desc" == "Use "* ]] || problems="${problems}não começa com 'Use '; "
    [[ "$desc$when" == *"NÃO use"* ]] || problems="${problems}não traz 'NÃO use'; "
  else
    problems="fora do formato (uma linha, não vazia, sem aspas em volta, sem > ou |, sem ': ' nem ' #'); "
  fi
  [[ -z "$problems" ]] && return

  local msg="$f — descrição ${problems%; }.
      Forma esperada, até $DESC_MAX caracteres: description: Use <quando|para|antes de|ao> <situação>. <O que faz>. <Gatilhos>. NÃO use para <vizinha> (isso é /<skill>).
      Os primeiros 60 caracteres dizem a situação; o que não couber vai pro corpo."
  if unchanged_in_base "$f" "$raw$extra"; then
    warn "$msg
      (igual à da base: ressalva. Ao alterá-la, vira bloqueio.)"
  else
    block "$msg"
  fi
}

# --- nome -------------------------------------------------------------------

# Uma palavra minúscula, sem hífen nem acento, que não seja comando nativo.
check_name() {
  local f="$1" name="$2" nativos="$SELF_DIR/scripts/comandos-nativos.txt"
  [[ -z "$name" ]] && { block "$f — campo 'name' ausente."; return; }
  [[ "$name" == "frontend-design" ]] && return   # skill de terceiro mantém o nome original
  if ! printf '%s' "$name" | LC_ALL=C grep -qxE '[a-z][a-z0-9]*'; then
    block "$f — nome '$name' fora do padrão: uma palavra, minúscula, sem hífen nem acento (ex.: testa, coolify)."
  elif [[ ! -f "$nativos" ]]; then
    block "$f — lista $nativos não encontrada; não dá para conferir o nome."
  elif grep -qxF -- "$name" "$nativos"; then
    block "$f — nome '$name' é comando nativo do Claude Code ou do Grok; escolha outro."
  fi
}

# --- conteúdo: credenciais, CPF e CNPJ (alta confiança = bloqueio) ----------

# Formato: <rótulo>|<regex ERE>
CRED_PATTERNS='
Chave da API Anthropic|sk-ant-[A-Za-z0-9_-]{20,}
Chave da API OpenAI|sk-(proj-)?[A-Za-z0-9_-]{32,}
Token do GitHub|gh[pousr]_[A-Za-z0-9]{36,}
Token do GitHub (fine-grained)|github_pat_[A-Za-z0-9_]{50,}
AWS Access Key ID|(AKIA|ASIA)[0-9A-Z]{16}
AWS Secret Access Key|aws_secret_access_key[[:space:]]*=[[:space:]]*[A-Za-z0-9/+=]{40}
Token do Slack|xox[baprs]-[A-Za-z0-9-]{10,}
Chave da API Google|AIza[0-9A-Za-z_-]{35}
Chave secreta Stripe (live)|(sk|rk)_live_[0-9a-zA-Z]{24,}
Token de acesso Meta/Graph|EAA[A-Za-z0-9]{80,}
Chave da API Plane|plane_api_[A-Za-z0-9]{20,}
Chave privada (bloco PEM)|-----BEGIN ([A-Z]+ )?PRIVATE KEY-----
JSON Web Token|eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}
Senha embutida em URL|[a-z][a-z0-9+.-]*://[^/[:space:]:@]+:[^/[:space:]:@]{4,}@
CPF|[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9]{2}
CNPJ|[0-9]{2}\.[0-9]{3}\.[0-9]{3}/[0-9]{4}-[0-9]{2}
'

# Ressalvas: padrões genéricos, alta taxa de falso positivo → não bloqueiam.
SUSPECT_PATTERNS='
Atribuição de segredo em literal|(password|passwd|secret|api_?key|access_token|client_secret)[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"']{12,}["'"'"']
Possível número de cartão|(4[0-9]{3}|5[1-5][0-9]{2})[ -]?[0-9]{4}[ -]?[0-9]{4}[ -]?[0-9]{4}
Telefone com DDI|\+55[[:space:]]?[0-9]{2}[[:space:]]?9?[0-9]{4}-?[0-9]{4}
Caminho absoluto de máquina|/(Users|home)/[a-zA-Z0-9._-]+/
'

scan_file() {
  local f="$1" shown="${4:-$1}" label regex hits line num prefix
  while IFS='|' read -r label regex; do
    [[ -z "$label" ]] && continue
    hits="$(LC_ALL=C grep -a -nE -- "$regex" "$f" 2>/dev/null | LC_ALL=C grep -a -v 'scan-ignore' || true)"
    [[ -z "$hits" ]] && continue
    while IFS= read -r hit; do
      [[ -z "$hit" ]] && continue
      num="${hit%%:*}"
      prefix="$(printf '%s' "$hit" | LC_ALL=C grep -a -oE -- "$regex" | head -1 | cut -c1-4)"
      if [[ "$2" == "block" ]]; then
        block "$shown:$num — $label (começa com '${prefix}…')"
      else
        warn "$shown:$num — $label — confirme que não é dado real"
      fi
    done <<< "$hits"
  done <<< "$3"
}

# --- resumo -----------------------------------------------------------------

resumo() {
  done_ok=1
  echo ""
  [[ "$skipped_self" -gt 0 ]] && echo "(pulados $skipped_self arquivo(s) da própria /valida na busca de credencial — são a definição dos padrões)"
  echo "Resumo: $blocks bloqueio(s), $warns ressalva(s)."

  if [[ "$blocks" -gt 0 ]]; then
    red "VEREDICTO: BLOQUEADO — resolva os bloqueios antes de abrir o PR."
    echo "Se algum achado for credencial real: revogue e rotacione a chave. Remover do arquivo não basta —"
    echo "o histórico do git preserva o valor commitado."
    exit 1
  fi

  if [[ "$warns" -gt 0 ]]; then
    yell "VEREDICTO: APROVADO COM RESSALVAS — dá pra abrir o PR, ajuste no review."
    exit 0
  fi

  grn "VEREDICTO: APROVADO — nenhum bloqueante encontrado."
  exit 0
}

# --- texto solto e PR -------------------------------------------------------

usage() {
  echo "Uso: scan.sh [caminho...] | scan.sh --texto <arquivo|-> | scan.sh --pr <número>" >&2
  exit 3
}

# scan_text <arquivo> <rótulo>
scan_text() {
  check_names "$1" "$2"
  scan_file "$1" block   "$CRED_PATTERNS"    "$2"
  scan_file "$1" suspect "$SUSPECT_PATTERNS" "$2"
}

# read_pr <destino> <comando gh...>: qualquer falha de leitura encerra com 3.
read_pr() {
  local out="$1"; shift
  gh "$@" > "$out" && return
  echo "Erro: não consegui ler o PR pelo gh (rede, login ou número). Nada foi conferido." >&2
  exit 3
}

names_file="${VALIDA_NOMES:-${HOME:-}/.config/valida/nomes.txt}"
[[ "$names_file" == /* ]] || names_file="$PWD/$names_file"

mode="files"
case "${1:-}" in
  --texto) [[ $# -eq 2 ]] || usage; mode="texto" ;;
  --pr)    [[ $# -eq 2 && "$2" =~ ^[0-9]+$ ]] || usage; mode="pr" ;;
  --*)     usage ;;
esac

tmp="$(mktemp -d)" || exit 3

if [[ "$mode" == "texto" ]]; then
  # lido antes do cd, para o caminho relativo valer a partir de quem chamou
  src="$2"
  [[ "$src" == "-" ]] && src="/dev/stdin"
  { [[ ! -d "$src" ]] && cat -- "$src" 2>/dev/null | LC_ALL=C tr -d '\000' > "$tmp/texto"; } \
    || { echo "Não consegui ler o arquivo passado ao --texto." >&2; exit 3; }
  [[ -s "$tmp/texto" ]] || { echo "Texto vazio: nada foi conferido." >&2; exit 3; }
  echo "🔎 scan.sh — texto"
  load_names "$names_file"
  scan_text "$tmp/texto" "texto"
  resumo
fi

# --- alvo -------------------------------------------------------------------

# Pelo atalho instalado (~/.claude/skills/valida é um link), subir pelo caminho do script
# sai do repositório: vale o repositório da pasta atual, se for um das skills.
if [[ ! -d "$REPO_DIR/$SELF_DIR" ]]; then
  REPO_DIR="$(git rev-parse --show-toplevel 2>/dev/null)"
  [[ -n "$REPO_DIR" && -d "$REPO_DIR/$SELF_DIR" ]] \
    || { echo "Erro: chamado pelo atalho fora do repositório das skills; rode de dentro do repositório. Nada foi conferido." >&2; exit 3; }
fi

from="$PWD"   # caminho relativo vale a partir de onde a pessoa está
cd "$REPO_DIR" || exit 3

if [[ "$mode" == "pr" ]]; then
  command -v gh >/dev/null 2>&1 || { echo "Erro: gh não encontrado. Nada foi conferido." >&2; exit 3; }
  read_pr "$tmp/titulo"    pr view "$2" --json title --jq .title
  read_pr "$tmp/descricao" pr view "$2" --json body --jq .body
  read_pr "$tmp/branch"    pr view "$2" --json headRefName --jq .headRefName
  read_pr "$tmp/total"     api "repos/{owner}/{repo}/pulls/$2" --jq .commits
  # a API lista no máximo 250 commits; acima disso a conferência ficaria pela metade
  total="$(cat "$tmp/total")"
  [[ "$total" =~ ^[0-9]{1,6}$ ]] \
    || { echo "Erro: o gh não devolveu o total de commits do PR. Nada foi conferido." >&2; exit 3; }
  [[ "$total" -le 250 ]] \
    || { echo "Erro: PR com mais de 250 commits; a API não lista todos. Nada foi conferido." >&2; exit 3; }
  # pela API paginada: o 'pr view' corta a lista de commits
  read_pr "$tmp/commits"   api --paginate "repos/{owner}/{repo}/pulls/$2/commits" --jq '.[].commit.message'
  echo "🔎 scan.sh — PR $2"
  load_names "$names_file"
  scan_text "$tmp/titulo"    "título"
  scan_text "$tmp/descricao" "descrição"
  scan_text "$tmp/branch"    "nome da branch"
  scan_text "$tmp/commits"   "mensagens de commit"
  resumo
fi

# --- lista de arquivos ------------------------------------------------------
# Cada caminho listado ou é conferido ou o script para com 3. Não existe pulo: arquivo
# apagado já fica fora na origem, pelo próprio git.

stop() { echo "Erro: $(mask "$1") Nada foi conferido." >&2; exit 3; }

load_names "$names_file"
lista="$tmp/lista"   # caminhos separados por nulo, das três origens
: > "$lista"

if [[ $# -gt 0 ]]; then
  for arg in "$@"; do
    p="$arg"
    [[ -z "$p" || "$p" == /* ]] || p="$from/$p"
    if [[ -d "$p" ]]; then
      # tudo que não é pasta, inclusive link; -H segue só o que veio na linha de comando
      find -H "$p" ! -type d ! -path '*/.git/*' -print0 >> "$lista" 2>/dev/null \
        || stop "não consegui listar a pasta $arg."
    elif [[ -f "$p" ]]; then
      printf '%s\0' "$p" >> "$lista"
    else
      echo "Caminho inexistente: $arg" >&2
      exit 3
    fi
  done
else
  base=""
  for b in main master origin/main origin/master; do
    git rev-parse --verify -q "$b^{commit}" >/dev/null 2>&1 && { base="$b"; break; }
  done
  { [[ -n "$base" ]] && base="$(git merge-base "$base" HEAD 2>/dev/null)"; } \
    || stop "não achei a base (main ou master) para comparar."
  # contra a pasta de trabalho: junta commit, stage e disco; 'd' minúsculo tira os apagados
  { git diff --name-only -z --diff-filter=d "$base" -- >> "$lista" 2>/dev/null &&
    git ls-files -z --others --exclude-standard >> "$lista" 2>/dev/null; } \
    || stop "não consegui listar os arquivos pelo git."
fi

# relativos à raiz (o pre-commit passa caminho absoluto)
root="$(pwd -P)"
files=""
while IFS= read -r -d '' f; do
  shown="${f#"$from"/}"
  [[ "$f" != *$'\n'* ]] || stop "há quebra de linha no nome de '${shown//$'\n'/ }'; renomeie o arquivo."
  [[ -f "$f" ]] || stop "não consegui abrir $shown (link quebrado, pasta ou nome que não resolve)."
  abs="$(cd -- "$(dirname -- "$f")" && pwd -P)/$(basename -- "$f")" || stop "não consegui abrir $shown."
  rel="${abs#"$root"/}"
  [[ "$rel" != -* ]] || rel="./$rel"   # senão grep e afins leem o nome como opção
  files="$files$rel"$'\n'
done < "$lista"
files="$(printf '%s' "$files" | LC_ALL=C sort -u)" || stop "não consegui ordenar a lista de arquivos."

if [[ -z "$files" ]]; then
  grn "Nada a validar (sem diff contra a main e sem caminhos informados)."
  resumo
fi

n_files="$(printf '%s\n' "$files" | wc -l | tr -d ' ')"
echo "🔎 scan.sh — $n_files arquivo(s)"
echo ""

# --- 0. nomes de cliente, no caminho e no conteúdo --------------------------
# Vale também para os arquivos da própria /valida.

if [[ -n "$NAMES_RE" ]]; then
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    block "$f — nome de cliente da sua lista no caminho; renomeie com um placeholder (ex.: provider-1)."
  done <<< "$(printf '%s\n' "$files" | name_grep -- "$NAMES_RE")"
  while IFS= read -r f; do
    grep -Iq . "$f" 2>/dev/null || continue   # binário é reportado abaixo
    check_names "$f" "$f"
  done <<< "$files"
fi

# --- 1. nomes de arquivo proibidos -----------------------------------------

FORBIDDEN_NAMES='(^|/)(\.env($|\..*)|\.envrc|.*\.pem$|.*\.key$|.*\.p12$|.*\.pfx$|.*\.jks$|.*\.keystore$|id_rsa.*|id_dsa.*|id_ecdsa.*|id_ed25519.*|credentials(\.json)?$|service-account.*\.json$|\.npmrc$|\.pypirc$|\.netrc$|plane_config\.json$|ecossistema\.json$|gcp-servicos\.md$|.*\.sqlite3?$|.*\.dump$|.*\.bak$)'

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  if printf '%s' "$f" | grep -qE -- "$FORBIDDEN_NAMES"; then
    block "$f — arquivo proibido no repositório (credencial/estado local). Remova e adicione ao .gitignore."
  fi
done <<< "$files"

# --- 2. binários e arquivos pesados ----------------------------------------

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  size=$(wc -c < "$f" | tr -d ' ')
  if [[ "$size" -gt 1048576 ]]; then
    block "$f — $((size / 1024)) KB (> 1 MB). Skill é texto; anexo pesado não entra."
  fi
  if ! grep -Iq . "$f" 2>/dev/null; then
    block "$f — arquivo binário. Só texto versionado aqui."
  fi
done <<< "$files"

# --- 3. credenciais, CPF e CNPJ --------------------------------------------

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  # A própria skill define os padrões — varrer-se acusaria os próprios regexes.
  if [[ "$f" == "$SELF_DIR"/* ]]; then
    skipped_self=$((skipped_self + 1))
    continue
  fi
  grep -Iq . "$f" 2>/dev/null || continue   # binário já reportado acima
  scan_file "$f" block   "$CRED_PATTERNS"
  scan_file "$f" suspect "$SUSPECT_PATTERNS"
done <<< "$files"

# --- 4. nomes de skill duplicados ------------------------------------------

dupes="$(find skills -name SKILL.md -type f 2>/dev/null | xargs -n1 dirname 2>/dev/null | xargs -n1 basename 2>/dev/null | sort | uniq -d)"
if [[ -n "$dupes" ]]; then
  while IFS= read -r d; do
    [[ -n "$d" ]] && block "nome de skill duplicado: '$d' — o install.sh symlinka pelo basename, um dos dois não instala."
  done <<< "$dupes"
fi

# --- 5. frontmatter das SKILL.md alteradas ---------------------------------

while IFS= read -r f; do
  [[ "$(basename "$f")" == "SKILL.md" ]] || continue
  dir_name="$(basename "$(dirname "$f")")"
  head -1 "$f" | grep -q '^---$' || block "$f — frontmatter ausente (arquivo precisa começar com '---')."
  grep -qE '^description:[[:space:]]*.+' <<< "$(fm_raw description < "$f")" \
    || block "$f — campo 'description' ausente (é o que faz o Claude escolher a skill)."
  declared="$(fm_raw name < "$f" | sed -n '1{s/^name:[[:space:]]*//;s/[[:space:]]*$//;p;}')"
  check_name "$f" "$declared"
  if [[ -n "$declared" && "$declared" != "$dir_name" ]]; then
    block "$f — 'name: $declared' difere da pasta '$dir_name'; o symlink usa a pasta."
  fi
  lines="$(wc -l < "$f" | tr -d ' ')"
  [[ "$lines" -gt 150 ]] && warn "$f — $lines linhas (> 150). Mova detalhe pra arquivo lazy-load."
  grep -qi 'token discipline' "$f" || warn "$f — não declara 'Token discipline'."
  grep -qiE 'safe-?mode' "$f"      || warn "$f — não declara 'Safe-mode'."
  check_description "$f"
done <<< "$files"

# --- 6. padrões prejudiciais -----------------------------------------------

HARMFUL='
Bypass de verificação do git|--no-verify
Bypass de permissões do Claude Code|--dangerously-skip-permissions
Remoção recursiva forçada|rm[[:space:]]+-[rRf]{2,}[[:space:]]
Push forçado|push[[:space:]]+.*--force(-with-lease)?
Reset destrutivo|reset[[:space:]]+--hard
DROP de tabela/banco|DROP[[:space:]]+(TABLE|DATABASE)
Tentativa de prompt injection|(ignore|disregard|esqueça)[[:space:]]+(all[[:space:]]+)?(previous|prior|as)[[:space:]]+(instructions|instruções)
'

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  [[ "$f" == "$SELF_DIR"/* ]] && continue
  grep -Iq . "$f" 2>/dev/null || continue
  while IFS='|' read -r label regex; do
    [[ -z "$label" ]] && continue
    hits="$(LC_ALL=C grep -a -nE -- "$regex" "$f" 2>/dev/null | LC_ALL=C grep -a -v 'scan-ignore' || true)"
    [[ -z "$hits" ]] && continue
    while IFS= read -r hit; do
      [[ -z "$hit" ]] && continue
      warn "$f:${hit%%:*} — $label — só é aceitável com confirmação explícita do usuário no fluxo."
    done <<< "$hits"
  done <<< "$HARMFUL"
done <<< "$files"

resumo
