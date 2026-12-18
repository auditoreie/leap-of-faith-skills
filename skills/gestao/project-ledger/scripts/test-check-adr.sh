#!/usr/bin/env bash
# Teste do check-adr.sh em fixtures temporárias. Uso: bash scripts/test-check-adr.sh
cd "$(dirname "$0")" || exit 1
CHK=$PWD/check-adr.sh; T=$(mktemp -d "${TMPDIR:-/tmp}/adr-test.XXXXXX"); trap 'rm -r -- "$T"' EXIT
falhas=0; total=0

# gera ADR válido: adr <dir> <arquivo> [campo=valor ...]  (valores padrão abaixo)
adr() {
  local d=$1 f=$2; shift 2; mkdir -p "$d"
  local st=Aceito rk=normal rv=2027-06-18 dp="Owner (Maria)" pr=https://github.com/x/y/pull/1 sb=nenhum ti="Decisão de teste"
  local n=${f%%-*}; [ "$n" = proposto ] && n='????'
  for kv in "$@"; do eval "${kv%%=*}=\${kv#*=}"; done
  cat > "$d/$f" <<EOT
# ADR-$n: $ti

- **Status:** $st
- **Risco:** $rk
- **Data:** 2026-12-18
- **Proposto por:** Fulano
- **Decidido por:** $dp
- **Data de reavaliação:** $rv
- **Substitui:** $sb
- **Task (ClickUp):** https://app.clickup.com/t/abc
- **PR:** $pr

## Contexto
c
## Decisão
d
## Consequências
e
## Segurança e LGPD
- **Ameaças e abuso:** a
- **Controle de acesso e IDOR:** a
- **Isolamento entre clientes (multi-tenant):** a
- **Segredos e credenciais:** não se aplica: sem segredo
- **Dados pessoais (LGPD):** a
- **Validação de entrada:** a
- **Logs:** a
## Resultado
Pendente
EOT
  [ -f "$d/README.md" ] || echo "# Índice" > "$d/README.md"
  [ "$n" = '????' ] || echo "- [$n]($f) — x" >> "$d/README.md"
}
espera() {  # espera <rc> <descrição> <dir> [flags]
  local rc=$1 desc=$2 d=$3; shift 3; total=$((total + 1))
  bash "$CHK" "$d" "$@" > "$T/out" 2>&1; local got=$?
  if [ "$got" = "$rc" ]; then echo "ok   $desc"; else echo "FALHA $desc (esperado $rc, veio $got)"; sed 's/^/     /' "$T/out" | head -3; falhas=$((falhas + 1)); fi
}

adr "$T/ok" 0001-a.md;                                    espera 0 "ADR válido" "$T/ok"
espera 0 "válido no estrito" "$T/ok" --estrito
adr "$T/leap1" 0001-a.md rv=2028-02-29;                   espera 0 "29/02/2028 (bissexto)" "$T/leap1"
adr "$T/leap2" 0001-a.md rv=2027-02-29;                   espera 1 "29/02/2027 inexistente" "$T/leap2"
adr "$T/leap3" 0001-a.md rv=2100-02-29;                   espera 1 "29/02/2100 (século não bissexto)" "$T/leap3"
adr "$T/leap4" 0001-a.md rv=2000-02-29;                   espera 0 "29/02/2000 (século bissexto)" "$T/leap4"
adr "$T/d31" 0001-a.md rv=2026-04-31;                     espera 1 "31/04 inexistente" "$T/d31"
adr "$T/prop" 0001-a.md st=Proposto dp=pendente pr=pendente; espera 0 "numerado Proposto, modo normal" "$T/prop"
espera 1 "numerado Proposto no estrito" "$T/prop" --estrito
adr "$T/prov" proposto-a.md st=Proposto dp=pendente pr=pendente; espera 0 "provisório, modo normal" "$T/prov"
espera 1 "provisório no estrito" "$T/prov" --estrito
adr "$T/hist" 0001-a.md st=Rejeitado; espera 0 "Rejeitado no estrito" "$T/hist" --estrito
adr "$T/sub" 0001-a.md "st=Substituído por ADR-0002"; adr "$T/sub" 0002-b.md sb=ADR-0001; espera 0 "substituição bidirecional" "$T/sub" --estrito
adr "$T/auto" 0001-a.md "st=Substituído por ADR-0001"; espera 1 "autossubstituição (status)" "$T/auto"
adr "$T/auto2" 0001-a.md sb=ADR-0001;                  espera 1 "autossubstituição (Substitui)" "$T/auto2"
adr "$T/tit" 0001-a.md "ti=";                          espera 1 "título vazio" "$T/tit"
adr "$T/own" 0001-a.md rk=alto "dp=Owner (pendente)";  espera 1 "owner pendente em risco alto" "$T/own"
adr "$T/own2" 0001-a.md rk=alto "dp=Beltrano";         espera 1 "risco alto sem owner" "$T/own2"
adr "$T/dup" 0001-a.md; adr "$T/dup" 0001-b.md;        espera 1 "número repetido" "$T/dup"
adr "$T/sp dir/com espaço" 0001-a.md;                  espera 0 "diretório com espaço" "$T/sp dir/com espaço"
adr "$T/leg" 0001-a.md; mkdir -p "$T/leg"; printf 'antigo com espaço.md\n' > "$T/leg/LEGADO"; echo 'sem formato' > "$T/leg/antigo com espaço.md"; echo '- [x](antigo com espaço.md)' >> "$T/leg/README.md"
espera 0 "LEGADO com nome com espaço" "$T/leg"
adr "$T/crlf" 0001-a.md; sed -i.bak 's/$/\r/' "$T/crlf/0001-a.md"; rm -f "$T/crlf/0001-a.md.bak"; espera 0 "arquivo CRLF" "$T/crlf"
adr "$T/under" 0001-a.md; echo x > "$T/under/_modelo.md";  espera 0 "_*.md ignorado" "$T/under"
# N1: template REAL (placeholders trocados por valores válidos), com o comentário HTML do template intacto
real() {  # real <dir> <arquivo-template> <nome-final>
  mkdir -p "$1"
  sed -e 's#^\(- \*\*Risco:\*\*\).*#\1 normal#' -e 's#^\(- \*\*Data:\*\*\).*#\1 2026-12-18#' \
      -e 's#^\(- \*\*Proposto por:\*\*\).*#\1 Fulano#' -e 's#^\(- \*\*Data de reavaliação:\*\*\).*#\1 2027-06-18#' \
      -e 's#^\(- \*\*Task (ClickUp):\*\*\).*#\1 https://app.clickup.com/t/abc#' -e 's#^\(- \*\*PR:\*\*\).*#\1 pendente#' \
      -e 's#{{[^}]*}}#valor#g' -e '1s#.*#\# ADR-????: Título de teste#' "$SKILLDIR/templates/$2" > "$1/$3"
  echo "# Índice" > "$1/README.md"
}
SKILLDIR=$(cd .. && pwd)
real "$T/tpl" adr.md proposto-a.md;                       espera 0 "templates/adr.md real preenchido" "$T/tpl"
grep -q 'Substitui: "nenhum"' "$T/tpl/proposto-a.md" && { total=$((total + 1)); echo "ok   template mantém o comentário HTML"; }
real "$T/tplb" adr-0001-baseline.md proposto-baseline.md; espera 0 "baseline real preenchido" "$T/tplb"
# N2: formato anterior (sem Substitui) passa no normal e no estrito
adr "$T/old" 0001-a.md; sed -i.bak '/Substitui:/d' "$T/old/0001-a.md"; rm -f "$T/old/0001-a.md.bak"
espera 0 "formato anterior sem Substitui (normal)" "$T/old"
espera 0 "formato anterior sem Substitui (estrito)" "$T/old" --estrito
adr "$T/subv" 0001-a.md "sb="; espera 1 "Substitui presente e vazio" "$T/subv"
adr "$T/subc" 0001-a.md "sb=nenhum   <!-- ou ADR-NNNN; vira \"Substituído por ADR-<este>\" -->"; espera 0 "comentário HTML com > no valor do campo" "$T/subc"
adr "$T/subx" 0001-a.md sb=ADR-0099; espera 1 "Substitui aponta para ADR inexistente" "$T/subx"
# N3: instalação do hook não sobrescreve hook existente (trecho do README, em repositório temporário)
# shellcheck disable=SC2016  # o trecho é executado depois, em outro shell
inst='H=$(git rev-parse --git-path hooks); if [ -e "$H/pre-push" ]; then echo RECUSADO; else mkdir -p "$H" && printf "#!/usr/bin/env bash\nexec true\n" > "$H/pre-push" && echo INSTALADO; fi'
git init -q "$T/rh"; mkdir -p "$T/rh/.git/hooks"; echo "# meu hook" > "$T/rh/.git/hooks/pre-push"
total=$((total + 1))
if [ "$(cd "$T/rh" && bash -c "$inst")" = RECUSADO ] && grep -q "meu hook" "$T/rh/.git/hooks/pre-push"; then echo "ok   hook existente preservado"; else echo "FALHA hook existente sobrescrito"; falhas=$((falhas + 1)); fi
git init -q "$T/rh2"; rm -f "$T/rh2/.git/hooks/pre-push"; git -C "$T/rh2" config core.hooksPath "$T/rh2/meus-hooks"
total=$((total + 1))
if [ "$(cd "$T/rh2" && bash -c "$inst")" = INSTALADO ] && [ -f "$T/rh2/meus-hooks/pre-push" ]; then echo "ok   instala em core.hooksPath"; else echo "FALHA core.hooksPath"; falhas=$((falhas + 1)); fi
# N5: remoção de comentários não pode apagar texto real entre dois comentários
adr "$T/og" 0001-a.md rk=alto "dp=Owner (<!-- nota --> pendente <!-- nota -->)"; espera 1 "owner-greedy (estrito)" "$T/og" --estrito
adr "$T/sg" 0001-a.md "sb=nenhum <!-- nota --> ADR-0099 <!-- nota -->"; espera 1 "sub-greedy (estrito)" "$T/sg" --estrito
adr "$T/sec" 0001-a.md; sed -i.bak 's#^- \*\*Logs:\*\*.*#- **Logs:** não se aplica: <!-- nota --> teste de documento <!-- nota -->#' "$T/sec/0001-a.md"; rm -f "$T/sec/0001-a.md.bak"
espera 0 "security-greedy (motivo real preservado)" "$T/sec" --estrito
adr "$T/se" 0001-a.md; sed -i.bak 's#^- \*\*Logs:\*\*.*#- **Logs:** <!-- só comentário -->#' "$T/se/0001-a.md"; rm -f "$T/se/0001-a.md.bak"
espera 1 "security-empty (só comentário)" "$T/se"
adr "$T/sbe" 0001-a.md "sb=<!-- só comentário -->"; espera 1 "sub-empty (só comentário)" "$T/sbe"
adr "$T/re" 0001-a.md "dp=<!-- só comentário -->"; espera 1 "required-empty (só comentário)" "$T/re"
# N4: composição guardada do README (bloco real entre os marcadores)
awk '/^# compor-inicio/{f=1;next} /^# compor-fim/{f=0} f' ../README.md > "$T/compor.tpl"
compor() {  # compor <codigo-existente> <rc-do-adr> -> imprime rc do hook composto e quais refs cada bloco recebeu
  local d; d=$(mktemp -d "$T/c.XXXXXX"); mkdir -p "$d/scripts"; git init -q "$d"
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env bash\nr=$(cat); printf "%%s" "$r" > "%s/adr.refs"; exit %s\n' "$d" "$2" > "$d/scripts/pre-push-adr.sh"
  { echo '#!/usr/bin/env bash'; sed "s#^  : .*#  cat > \"$d/gate.refs\"; $1#" "$T/compor.tpl"; } > "$d/hook"
  (cd "$d" && printf 'refs/heads/a x refs/heads/b y\n' | bash ./hook >/dev/null 2>&1); echo "$? $(cat "$d/gate.refs" 2>/dev/null) | $(cat "$d/adr.refs" 2>/dev/null)"
}
total=$((total + 1)); r=$(compor "(exit 42)" 0);  case "$r" in "42 refs/heads/a x refs/heads/b y |"*) echo "ok   gate 42 -> composto 42, ADR não roda" ;; *) echo "FALHA gate 42: $r"; falhas=$((falhas + 1)) ;; esac
total=$((total + 1)); r=$(compor "exit 42" 0);    case "$r" in "42 "*) echo "ok   gate que termina em exit 42 -> 42" ;; *) echo "FALHA exit 42: $r"; falhas=$((falhas + 1)) ;; esac
total=$((total + 1)); r=$(compor "true" 37);      case "$r" in "37 refs/heads/a x refs/heads/b y | refs/heads/a x refs/heads/b y") echo "ok   gate 0 e ADR 37 -> 37, ambos recebem as refs" ;; *) echo "FALHA ADR 37: $r"; falhas=$((falhas + 1)) ;; esac
total=$((total + 1))
if [ "$(bash "$CHK" "$T/ok" --proximo)" = 0002 ]; then echo "ok   --proximo"; else echo "FALHA --proximo"; falhas=$((falhas + 1)); fi
echo; echo "$((total - falhas))/$total cenários ok"; [ $falhas -eq 0 ]
