#!/usr/bin/env bash
# check-adr.sh — valida os ADRs de um repositório. Copie para <repo>/scripts/ (CI e hook local).
#
# Uso: check-adr.sh [dir=docs/adr] [--estrito] [--proximo] [--vencidos]
#   (padrão)    valida; sai com 1 se houver erro. Aceita ADR provisório (proposto-<slug>.md)
#   --estrito   modo de merge (alias: --sem-provisorio): rejeita provisório e qualquer ADR
#               Proposto, com "Decidido por" ou "PR" pendente. Rode na árvore já atualizada
#               com o destino, depois de atribuir o número definitivo.
#   --proximo   imprime o próximo número livre (4 dígitos), contando o legado, e sai
#   --vencidos  lista ADRs Aceitos com reavaliação vencida e sai
# ADRs fora do padrão (legado) entram em `<dir>/LEGADO` (um nome de arquivo por linha, # comenta):
# ficam isentos de campos e status, mas precisam constar no índice e contam na numeração.
# Nome que não começa por `NNN-` exige o número numa segunda coluna: `adr-007.md 7`.
# Índice: o arquivo precisa ser o destino exato de um link Markdown, `](arquivo)` ou `](<arquivo>)`;
# comentário HTML do README é ignorado.
# Comentário HTML (<!-- ou -->) em linha de campo ou de item de Segurança é ERRO (falha fechado);
# observações vão em linha separada, que é ignorada.
# `Substitui` é opcional: ausente vale "nenhum" (formato anterior); se presente, é validado.
# Arquivos `README.md` e `_*.md` (guia, modelo) são ignorados.
# Somente leitura. Compatível com bash 3.2 (macOS) e Linux; aceita caminhos com espaço.
export LC_ALL=C
dir=docs/adr; estrito=0; modo=check
for a in "$@"; do
  case "$a" in
    --estrito|--sem-provisorio) estrito=1 ;;
    --proximo) modo=proximo ;;
    --vencidos) modo=vencidos ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    -*) echo "opção desconhecida: $a" >&2; exit 2 ;;
    *) dir=$a ;;
  esac
done
[ -d "$dir" ] || { echo "diretório não encontrado: $dir" >&2; exit 2; }

legado=""; leg_nums=""   # legado: nomes; leg_nums: linhas "numero<TAB>arquivo" (segunda coluna opcional)
if [ -f "$dir/LEGADO" ]; then
  re_col='^(.*\.md)[[:space:]]+([0-9]+)$'
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    if [[ "$l" =~ $re_col ]]; then
      legado="$legado${BASH_REMATCH[1]}
"; leg_nums="$leg_nums$((10#${BASH_REMATCH[2]}))	${BASH_REMATCH[1]}
"
    else legado="$legado$l
"; fi
  done <<EOT
$(tr -d '\r' < "$dir/LEGADO" | sed 's/#.*//; s/[[:space:]]*$//; /^$/d')
EOT
fi
# índice: README sem comentários HTML (inclusive de várias linhas); o arquivo só conta como destino
# exato de link Markdown, "](arquivo)" ou "](<arquivo>)" (a forma com <> serve a nomes com espaço)
indice=""
[ -f "$dir/README.md" ] && indice=$(tr -d '\r' < "$dir/README.md" | awk '{
  line=$0; out=""
  while (1) {
    if (inc) { p=index(line,"-->"); if (!p) { line=""; break } line=substr(line,p+3); inc=0 }
    else { p=index(line,"<!--"); if (!p) { out=out line; line=""; break } out=out substr(line,1,p-1) " "; line=substr(line,p+4); inc=1 }
  }
  print out }')
no_indice() { printf '%s\n' "$indice" | grep -qF -- "]($1)" || printf '%s\n' "$indice" | grep -qF -- "](<$1>)"; }
is_legado() { printf '%s\n' "$legado" | grep -qxF -- "$1"; }
lf() { tr -d '\r' < "$1"; }
# campo "- **Nome:** valor" -> valor sem espaços nas pontas
campo() { lf "$1" | awk -v p="- **$2:**" 'index($0,p)==1 { v=substr($0,length(p)+1); gsub(/^[ \t]+|[ \t]+$/,"",v); print v; exit }'; }
tem_campo() { lf "$1" | grep -q "^- \*\*$2:\*\*"; }
# corpo de "## Nome" até o próximo "##"
secao() { lf "$1" | awk -v n="## $2" '$0==n||index($0,n" ")==1 {f=1;next} /^## /{f=0} f'; }
# data AAAA-MM-DD existente no calendário (bissexto incluso)
data_valida() {
  [[ "$1" =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})$ ]] || return 1
  local y=$((10#${BASH_REMATCH[1]})) m=$((10#${BASH_REMATCH[2]})) d=$((10#${BASH_REMATCH[3]})) max
  [ "$m" -ge 1 ] && [ "$m" -le 12 ] && [ "$d" -ge 1 ] || return 1
  case $m in 4|6|9|11) max=30 ;; 2) if [ $((y % 4)) -eq 0 ] && { [ $((y % 100)) -ne 0 ] || [ $((y % 400)) -eq 0 ]; }; then max=29; else max=28; fi ;; *) max=31 ;; esac
  [ "$d" -le "$max" ]
}

files=()
for f in "$dir"/*.md; do
  [ -e "$f" ] || continue
  b=${f##*/}
  case "$b" in README.md|_*) continue ;; esac
  files+=("$f")
done

nums=""   # linhas "numero<TAB>arquivo"
leg_sem=""  # legado sem número (nem prefixo NNN- nem segunda coluna em LEGADO)
for f in ${files[@]+"${files[@]}"}; do
  b=${f##*/}
  n=""
  is_legado "$b" && n=$(printf '%s' "$leg_nums" | awk -F'\t' -v b="$b" '$2==b{print $1; exit}')
  [ -n "$n" ] || n=$(printf '%s' "$b" | sed -n 's/^\([0-9][0-9]*\)-.*/\1/p')
  if [ -n "$n" ]; then nums="$nums$((10#$n))	$b
"
  elif is_legado "$b"; then leg_sem="$leg_sem$b
"; fi
done
msg_leg() { echo "legado sem número: acrescente o número em LEGADO, ex.: '$1 7' (nome não começa por NNN-)"; }

if [ "$modo" = proximo ]; then
  if [ -n "$leg_sem" ]; then
    while IFS= read -r b; do [ -n "$b" ] && { echo "ERRO $b: $(msg_leg "$b")" >&2; }; done <<EOT
$leg_sem
EOT
    exit 1
  fi
  max=$(printf '%s' "$nums" | awk -F'\t' 'NF && $1>m { m=$1 } END{print m+0}')
  printf '%04d\n' $((max + 1)); exit 0
fi

hoje=$(date +%F)
if [ "$modo" = vencidos ]; then
  for f in ${files[@]+"${files[@]}"}; do
    b=${f##*/}; is_legado "$b" && continue
    st=$(campo "$f" Status); rv=$(campo "$f" "Data de reavaliação")
    if [ "$st" = Aceito ] && data_valida "$rv" && [[ ! "$rv" > "$hoje" ]]; then printf '%s  %s\n' "$rv" "$b"; fi
  done | sort; exit 0
fi

erros=0
err() { echo "ERRO $1: $2"; erros=$((erros + 1)); }
# "não se aplica" (sem acento, minúsculo, espaços colapsados): retire o prefixo e toda pontuação e
# espaço seguintes; o que sobrar precisa ter motivo (3+ letras). Valor sem esse prefixo é conteúdo.
norm() {
  # sequências literais (em LC_ALL=C um [..] casaria byte a byte)
  printf '%s' "$1" | sed -e 's/Ã/a/g;s/Á/a/g;s/À/a/g;s/Â/a/g;s/ã/a/g;s/á/a/g;s/à/a/g;s/â/a/g;s/É/e/g;s/Ê/e/g;s/é/e/g;s/ê/e/g;s/Í/i/g;s/í/i/g;s/Ó/o/g;s/Ô/o/g;s/Õ/o/g;s/ó/o/g;s/ô/o/g;s/õ/o/g;s/Ú/u/g;s/ú/u/g;s/Ç/c/g;s/ç/c/g' \
    | tr '[:upper:]' '[:lower:]' | tr -s '[:space:]' ' '
}
motivo_ok() {
  local n; n=$(norm "$1")
  case "$n" in
    "nao se aplica"*)
      n=${n#"nao se aplica"}
      case "$n" in [a-z0-9]*) return 1 ;; esac            # "nao se aplicaXYZ": não é a forma certa
      n=$(printf '%s' "$n" | sed 's/^[^a-z0-9]*//')
      [ "$(printf '%s' "$n" | tr -cd '[:lower:]' | wc -c)" -ge 3 ] ;;
    *) return 0 ;;
  esac
}
vazio() { [ -z "$1" ] || printf '%s' "$1" | grep -q '{{'; }
pendente() { printf '%s' "$1" | grep -qiE '(^|[^a-z])(pendente|a definir|tbd)([^a-z]|$)'; }

# numeração: repetido só passa se TODOS os envolvidos forem legado
for n in $(printf '%s' "$nums" | awk -F'\t' 'NF{print $1}' | sort | uniq -d); do
  grupo=$(printf '%s' "$nums" | awk -F'\t' -v n="$n" '$1==n{print $2}')
  while IFS= read -r b; do
    [ -n "$b" ] || continue
    is_legado "$b" || { err "$b" "número $n repetido entre: $(printf '%s' "$grupo" | tr '\n' ' ')"; break; }
  done <<EOT
$grupo
EOT
done

for f in ${files[@]+"${files[@]}"}; do
  b=${f##*/}
  if is_legado "$b"; then
    printf '%s' "$leg_sem" | grep -qxF -- "$b" && err "$b" "$(msg_leg "$b")"
    no_indice "$b" || err "$b" "legado fora do índice README.md"
    continue
  fi
  prov=0
  case "$b" in
    proposto-*.md) prov=1; [ $estrito = 1 ] && err "$b" "ADR provisório no modo estrito: atribua o número definitivo (--proximo) e aceite" ;;
  esac
  [[ "$b" =~ ^([0-9]{4}|proposto)-[a-z0-9-]+\.md$ ]] || err "$b" "nome fora do padrão NNNN-slug.md ou proposto-slug.md (ou liste em LEGADO)"
  h=$(lf "$f" | head -1)
  if [[ "$h" =~ ^#\ ADR-([0-9]{4}|\?\?\?\?):\ (.*)$ ]]; then
    tit=${BASH_REMATCH[2]}
    if [ -z "$(printf '%s' "$tit" | tr -d '[:space:]')" ] || printf '%s' "$tit" | grep -q '{{'; then err "$b" "título vazio ou com placeholder"; fi
    [ $prov = 1 ] || [ "${h:6:4}" = "${b:0:4}" ] || err "$b" "número do título difere do nome do arquivo"
  else
    err "$b" "título deve ser '# ADR-NNNN: <título>' (ou ADR-????: se provisório)"
  fi
  lf "$f" | grep -q '{{' && err "$b" "placeholder {{...}} sem preencher"
  lf "$f" | grep -qE '^- \*\*.*(<!--|-->)' && err "$b" "comentário HTML não é permitido na linha do campo; ponha a observação em linha separada"

  for c in Status Risco Data "Proposto por" "Decidido por" "Data de reavaliação" "Task (ClickUp)" PR; do
    vazio "$(campo "$f" "$c")" && err "$b" "campo obrigatório vazio: $c"
  done
  st=$(campo "$f" Status); rk=$(campo "$f" Risco); dp=$(campo "$f" "Decidido por")
  tk=$(campo "$f" "Task (ClickUp)"); pr=$(campo "$f" PR); sb=$(campo "$f" Substitui); sb=${sb:-nenhum}  # ausente = nenhum (formato anterior)
  if tem_campo "$f" Substitui && vazio "$(campo "$f" Substitui)"; then err "$b" "campo obrigatório vazio: Substitui (use 'nenhum')"; fi
  meu=""; [[ "$b" =~ ^[0-9]{4}- ]] && meu=$((10#${b:0:4}))
  case "$st" in
    Proposto|Aceito|Descontinuado|Rejeitado|"") ;;
    "Substituído por ADR-"*)
      s=${st#"Substituído por ADR-"}
      if ! { [[ "$s" =~ ^[0-9]{3,4}$ ]] && printf '%s' "$nums" | awk -F'\t' -v n="$((10#$s))" '$1==n{f=1} END{exit !f}'; }; then
        err "$b" "'$st' aponta para ADR inexistente"
      elif [ -n "$meu" ] && [ "$((10#$s))" = "$meu" ]; then
        err "$b" "ADR não pode substituir a si mesmo"
      fi ;;
    *) err "$b" "status inválido '$st' (use Proposto, Aceito, Substituído por ADR-NNNN, Descontinuado ou Rejeitado)" ;;
  esac
  if [ -n "$sb" ] && [ "$sb" != nenhum ]; then
    # lista separada por vírgula, lida sem expansão de nome de arquivo nem divisão por espaço
    nref=0; rest=$sb; fim=0
    while [ $fim = 0 ]; do
      case "$rest" in *,*) s=${rest%%,*}; rest=${rest#*,} ;; *) s=$rest; fim=1 ;; esac
      s=${s#"${s%%[![:space:]]*}"}; s=${s%"${s##*[![:space:]]}"}
      nref=$((nref + 1))
      if ! [[ "$s" =~ ^ADR-[0-9]{3,4}$ ]] || ! printf '%s' "$nums" | awk -F'\t' -v n="$((10#${s#ADR-}))" '$1==n{f=1} END{exit !f}'; then
        err "$b" "Substitui deve ser 'nenhum' ou ADR-NNNN existente, separados por vírgula (sem itens vazios): '$s'"
      elif [ -n "$meu" ] && [ "$((10#${s#ADR-}))" = "$meu" ]; then
        err "$b" "ADR não pode substituir a si mesmo"
      fi
    done
  fi
  [ $prov = 1 ] && [ -n "$st" ] && [ "$st" != Proposto ] && err "$b" "ADR provisório deve estar Proposto"
  case "$rk" in normal|alto|"") ;; *) err "$b" "Risco deve ser normal ou alto" ;; esac
  for d in Data "Data de reavaliação"; do
    v=$(campo "$f" "$d"); vazio "$v" || data_valida "$v" || err "$b" "$d deve ser uma data real AAAA-MM-DD: '$v'"
  done
  [[ -z "$tk" ]] || [[ "$tk" =~ ^https?:// ]] || err "$b" "Task (ClickUp) deve ser uma URL"
  if [ -n "$st" ] && [ "$st" != Proposto ]; then
    pendente "$dp" && err "$b" "Decidido por não pode ficar pendente em status $st"
    [[ "$pr" =~ ^https?:// ]] || err "$b" "PR deve ser uma URL fora do status Proposto"
  fi
  if [ $estrito = 1 ]; then
    [ "$st" = Proposto ] && err "$b" "ADR ainda Proposto no modo estrito (aceite antes do merge)"
    pendente "$dp" && err "$b" "Decidido por pendente no modo estrito"
    [[ "$pr" =~ ^https?:// ]] || err "$b" "PR sem URL no modo estrito"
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
    v=$(printf '%s\n' "$sec" | awk -v p="- **$l:**" 'index($0,p)==1{v=substr($0,length(p)+1); gsub(/^[ \t]+|[ \t]+$/,"",v); print v; exit}')
    if vazio "$v"; then err "$b" "Segurança e LGPD: item vazio: $l"
    elif ! motivo_ok "$v"; then err "$b" "Segurança e LGPD: '$l' sem motivo após 'não se aplica:'"; fi
  done

  [ $prov = 1 ] || no_indice "$b" || err "$b" "ausente do índice README.md"
done

if [ $erros -eq 0 ]; then
  echo "OK: ${#files[@]} ADR(s) válidos em $dir"
else
  echo "$erros erro(s)"; exit 1
fi
