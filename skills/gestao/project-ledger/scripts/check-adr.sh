#!/usr/bin/env bash
# check-adr.sh — valida os ADRs de um repositório. Copie para <repo>/scripts/ e rode no CI.
#
# Uso: check-adr.sh [dir=docs/adr] [--sem-provisorio] [--proximo] [--vencidos]
#   (padrão)          valida; sai com 1 se houver erro
#   --sem-provisorio  falha se sobrar ADR provisório (proposto-<slug>.md); use na main
#   --proximo         imprime o próximo número livre (4 dígitos) e sai
#   --vencidos        lista ADRs Aceitos com reavaliação vencida e sai
# ADRs fora do padrão (legado) entram numa lista `<dir>/LEGADO` (um arquivo por linha, # comenta):
# ficam isentos de campos e status, mas precisam constar no índice e contam na numeração.
# Somente leitura: nunca altera arquivos. Compatível com bash 3.2 (macOS) e Linux.
export LC_ALL=C
dir=docs/adr; sem_prov=0; modo=check
for a in "$@"; do
  case "$a" in
    --sem-provisorio) sem_prov=1 ;;
    --proximo) modo=proximo ;;
    --vencidos) modo=vencidos ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    -*) echo "opção desconhecida: $a" >&2; exit 2 ;;
    *) dir=$a ;;
  esac
done
[ -d "$dir" ] || { echo "diretório não encontrado: $dir" >&2; exit 2; }

legado=""
[ -f "$dir/LEGADO" ] && legado=$(sed 's/#.*//; s/[[:space:]]*$//; /^$/d' "$dir/LEGADO")
is_legado() { printf '%s\n' "$legado" | grep -qxF -- "$1"; }
# campo "- **Nome:** valor" -> valor sem espaços nas pontas
campo() { awk -v p="- **$2:**" 'index($0,p)==1 { v=substr($0,length(p)+1); gsub(/^[ \t]+|[ \t\r]+$/,"",v); print v; exit }' "$1"; }
# corpo de "## Nome" até o próximo "##"
secao() { awk -v n="## $2" '$0==n||index($0,n" ")==1 {f=1;next} /^## /{f=0} f' "$1"; }

files=""
for f in "$dir"/*.md; do
  [ -e "$f" ] && [ "$(basename "$f")" != README.md ] && files="$files$f
"
done
nums=""   # linhas "numero arquivo"
for f in $files; do
  b=$(basename "$f")
  n=$(printf '%s' "$b" | sed -n 's/^\([0-9][0-9]*\)-.*/\1/p')
  [ -n "$n" ] && nums="$nums$((10#$n)) $b
"
done

if [ "$modo" = proximo ]; then
  max=$(printf '%s' "$nums" | awk 'NF{ if ($1>m) m=$1 } END{print m+0}')
  printf '%04d\n' $((max + 1)); exit 0
fi

hoje=$(date +%F)
if [ "$modo" = vencidos ]; then
  for f in $files; do
    b=$(basename "$f"); is_legado "$b" && continue
    st=$(campo "$f" Status); rv=$(campo "$f" "Data de reavaliação")
    [ "$st" = Aceito ] && [[ "$rv" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ ! "$rv" > "$hoje" ]] && echo "$rv  $b"
  done | sort; exit 0
fi

erros=0
err() { echo "ERRO $1: $2"; erros=$((erros + 1)); }
vazio() { [ -z "$1" ] || printf '%s' "$1" | grep -q '{{'; }

# numeração: repetido só passa se TODOS os envolvidos forem legado
for n in $(printf '%s' "$nums" | awk 'NF{print $1}' | sort | uniq -d); do
  grupo=$(printf '%s' "$nums" | awk -v n="$n" '$1==n{print $2}')
  for b in $grupo; do is_legado "$b" || { err "$b" "número $n repetido: $(echo "$grupo" | tr '\n' ' ')"; break; }; done
done

for f in $files; do
  b=$(basename "$f")
  if is_legado "$b"; then
    grep -qF "($b)" "$dir/README.md" 2>/dev/null || err "$b" "legado fora do índice README.md"
    continue
  fi
  prov=0
  case "$b" in
    proposto-*.md) prov=1; [ $sem_prov = 1 ] && err "$b" "ADR provisório na main: rode o aceite (número definitivo)" ;;
  esac
  [[ "$b" =~ ^([0-9]{4}|proposto)-[a-z0-9-]+\.md$ ]] || err "$b" "nome fora do padrão NNNN-slug.md ou proposto-slug.md (ou liste em LEGADO)"
  h=$(head -1 "$f")
  [[ "$h" =~ ^#\ ADR-([0-9]{4}|\?\?\?\?):\  ]] || err "$b" "título deve ser '# ADR-NNNN: ...' (ou ADR-????: se provisório)"
  if [ $prov = 0 ]; then
    [ "${h:6:4}" = "${b:0:4}" ] || err "$b" "número do título difere do nome do arquivo"
  fi
  grep -q '{{' "$f" && err "$b" "placeholder {{...}} sem preencher"

  for c in Status Risco Data "Proposto por" "Decidido por" "Data de reavaliação" "Task (ClickUp)" PR; do
    vazio "$(campo "$f" "$c")" && err "$b" "campo obrigatório vazio: $c"
  done
  st=$(campo "$f" Status); rk=$(campo "$f" Risco); dp=$(campo "$f" "Decidido por")
  tk=$(campo "$f" "Task (ClickUp)"); pr=$(campo "$f" PR)
  case "$st" in
    Proposto|Aceito|Descontinuado|Rejeitado|"") ;;
    "Substituído por ADR-"*)
      s=${st#"Substituído por ADR-"}
      if ! { [[ "$s" =~ ^[0-9]{3,4}$ ]] && printf '%s' "$nums" | awk -v n="$((10#$s))" '$1==n{f=1} END{exit !f}'; }; then
        err "$b" "'$st' aponta para ADR inexistente"
      fi ;;
    *) err "$b" "status inválido '$st' (use Proposto, Aceito, Substituído por ADR-NNNN, Descontinuado ou Rejeitado)" ;;
  esac
  [ $prov = 1 ] && [ -n "$st" ] && [ "$st" != Proposto ] && err "$b" "ADR provisório deve estar Proposto"
  case "$rk" in normal|alto|"") ;; *) err "$b" "Risco deve ser normal ou alto" ;; esac
  for d in Data "Data de reavaliação"; do
    v=$(campo "$f" "$d"); vazio "$v" || [[ "$v" =~ ^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$ ]] || err "$b" "$d deve ser AAAA-MM-DD"
  done
  [[ -z "$tk" ]] || [[ "$tk" =~ ^https?:// ]] || err "$b" "Task (ClickUp) deve ser uma URL"
  if [ "$st" != Proposto ] && [ -n "$st" ]; then
    [ "$dp" = pendente ] && err "$b" "Decidido por não pode ficar 'pendente' em status $st"
    [[ "$pr" =~ ^https?:// ]] || err "$b" "PR deve ser uma URL fora do status Proposto"
  fi
  if [ "$st" = Aceito ] && [ "$rk" = alto ]; then
    printf '%s' "$dp" | grep -qi 'owner' || err "$b" "risco alto: Decidido por deve registrar o owner"
  fi

  for s in Contexto Decisão Consequências "Segurança e LGPD" Resultado; do
    [ -n "$(secao "$f" "$s" | tr -d '[:space:]')" ] || err "$b" "seção vazia ou ausente: $s"
  done
  sec=$(secao "$f" "Segurança e LGPD")
  for l in "Ameaças e abuso" "Controle de acesso e IDOR" "Isolamento entre clientes (multi-tenant)" \
           "Segredos e credenciais" "Dados pessoais (LGPD)" "Validação de entrada" Logs; do
    v=$(printf '%s\n' "$sec" | awk -v p="- **$l:**" 'index($0,p)==1{v=substr($0,length(p)+1); gsub(/^[ \t]+|[ \t\r]+$/,"",v); print v; exit}')
    if vazio "$v"; then err "$b" "Segurança e LGPD: item vazio: $l"
    elif printf '%s' "$v" | grep -qiE '^n(ã|a)o se aplica:?$'; then err "$b" "Segurança e LGPD: '$l' sem motivo após 'não se aplica:'"; fi
  done

  [ $prov = 1 ] || grep -qF "($b)" "$dir/README.md" 2>/dev/null || err "$b" "ausente do índice README.md"
done

if [ $erros -eq 0 ]; then
  echo "OK: $(printf '%s' "$files" | grep -c .) ADR(s) válidos em $dir"
else
  echo "$erros erro(s)"; exit 1
fi
