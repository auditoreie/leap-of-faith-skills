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
assere() {  # assere <descrição> <comando...>: o comando precisa dar 0; senão conta como FALHA
  local desc=$1; shift; total=$((total + 1))
  if "$@"; then echo "ok   $desc"; else echo "FALHA $desc"; falhas=$((falhas + 1)); fi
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
adr "$T/leg" 0001-a.md; mkdir -p "$T/leg"; printf 'antigo com espaço.md 9\n' > "$T/leg/LEGADO"; echo 'sem formato' > "$T/leg/antigo com espaço.md"; echo '- [x](<antigo com espaço.md>)' >> "$T/leg/README.md"
espera 0 "LEGADO com nome com espaço (índice com <>)" "$T/leg"
adr "$T/leg2" 0001-a.md; printf 'antigo com espaço.md 9\n' > "$T/leg2/LEGADO"; echo 'sem formato' > "$T/leg2/antigo com espaço.md"; echo '- [x](antigo com espaço.md)' >> "$T/leg2/README.md"
espera 1 "LEGADO com nome com espaço (índice sem <>)" "$T/leg2"
adr "$T/crlf" 0001-a.md; sed -i.bak 's/$/\r/' "$T/crlf/0001-a.md"; rm -f "$T/crlf/0001-a.md.bak"; espera 0 "arquivo CRLF" "$T/crlf"
adr "$T/under" 0001-a.md; echo x > "$T/under/_modelo.md";  espera 0 "_*.md ignorado" "$T/under"
# N1: template REAL (placeholders trocados por valores válidos), com o comentário HTML do template intacto
real() {  # real <dir> <arquivo-template> <nome-final>
  mkdir -p "$1"
  sed -e 's#^\(- \*\*Risco:\*\*\).*#\1 normal#' -e 's#^\(- \*\*Data:\*\*\).*#\1 2026-12-18#' \
      -e 's#^\(- \*\*Proposto por:\*\*\).*#\1 Fulano#' -e 's#^\(- \*\*Data de reavaliação:\*\*\).*#\1 2027-06-18#' \
      -e 's#^\(- \*\*Task (ClickUp):\*\*\).*#\1 https://app.clickup.com/t/abc#' -e 's#^\(- \*\*PR:\*\*\).*#\1 pendente#' \
      -e '/^Preencha todos os itens/!s#{{[^}]*}}#valor#g' -e '1s#.*#\# ADR-????: Título de teste#' "$SKILLDIR/templates/$2" > "$1/$3"
  echo "# Índice" > "$1/README.md"
}
SKILLDIR=$(cd .. && pwd)
real "$T/tpl" adr.md proposto-a.md;                       espera 0 "templates/adr.md real preenchido" "$T/tpl"
assere "template mantém o comentário HTML" grep -q 'Substitui: "nenhum"' "$T/tpl/proposto-a.md"
real "$T/tplb" adr-0001-baseline.md proposto-baseline.md; espera 0 "baseline real preenchido" "$T/tplb"
# N2: formato anterior (sem Substitui) passa no normal e no estrito
adr "$T/old" 0001-a.md; sed -i.bak '/Substitui:/d' "$T/old/0001-a.md"; rm -f "$T/old/0001-a.md.bak"
espera 0 "formato anterior sem Substitui (normal)" "$T/old"
espera 0 "formato anterior sem Substitui (estrito)" "$T/old" --estrito
adr "$T/subv" 0001-a.md "sb="; espera 1 "Substitui presente e vazio" "$T/subv"
adr "$T/subc" 0001-a.md "sb=nenhum   <!-- ou ADR-NNNN; vira \"Substituído por ADR-<este>\" -->"; espera 1 "comentário único na linha do campo" "$T/subc"
adr "$T/sepc" 0001-a.md; sed -i.bak 's|^## Contexto|<!-- observação em linha separada -->\n## Contexto|' "$T/sepc/0001-a.md"; rm -f "$T/sepc/0001-a.md.bak"; espera 0 "comentário em linha separada é ignorado" "$T/sepc" --estrito
adr "$T/unc" 0001-a.md rk=alto "dp=Owner (<!-- nota sem fechamento) pendente"; espera 1 "comentário sem fechamento (estrito)" "$T/unc" --estrito
adr "$T/subx" 0001-a.md sb=ADR-0099; espera 1 "Substitui aponta para ADR inexistente" "$T/subx"
# Substitui sem referência válida; "NÃO SE APLICA:" sem motivo (maiúsculas acentuadas) em todos os 7 itens
adr "$T/subm" 0001-a.md "sb=,"; espera 1 "Substitui só com vírgula" "$T/subm"
adr "$T/subn" 0001-a.md "sb=nenhum"; adr "$T/subn" 0002-b.md sb=ADR-0001,; espera 1 "Substitui com vírgula final (item vazio)" "$T/subn"
for it in "Ameaças e abuso" "Controle de acesso e IDOR" "Isolamento entre clientes (multi-tenant)" "Segredos e credenciais" "Dados pessoais (LGPD)" "Validação de entrada" Logs; do
  for forma in "NÃO SE APLICA:" "Não se aplica:" "não se aplica:"; do
    d="$T/na-$RANDOM"; adr "$d" 0001-a.md
    awk -v p="- **$it:**" -v f="$forma" 'index($0,p)==1{print p " " f; next} {print}' "$d/0001-a.md" > "$d/x" && mv "$d/x" "$d/0001-a.md"
    espera 1 "'$forma' sem motivo em $it" "$d"
  done
done
adr "$T/nam" 0001-a.md; sed -i.bak 's#^- \*\*Logs:\*\*.*#- **Logs:** NÃO SE APLICA: sem log de dados#' "$T/nam/0001-a.md"; rm -f "$T/nam/0001-a.md.bak"; espera 0 "NÃO SE APLICA com motivo" "$T/nam"
# --- rodada final: regras que só aceitam a forma certa ---
# "não se aplica" sem motivo: as nove variações do juiz nos sete itens; e positivos com motivo
ITENS=("Ameaças e abuso" "Controle de acesso e IDOR" "Isolamento entre clientes (multi-tenant)" "Segredos e credenciais" "Dados pessoais (LGPD)" "Validação de entrada" Logs)
seg() {  # seg <dir> <item> <valor>: ADR válido com o item trocado
  adr "$1" 0001-a.md
  awk -v p="- **$2:**" -v v="$3" 'index($0,p)==1{print p " " v; next} {print}' "$1/0001-a.md" > "$1/x" && mv "$1/x" "$1/0001-a.md"
}
k=0
for forma in "NÃO SE APLICA:" "nÃo Se ApLiCa:" "NaO sE ApLiCa:" "não se aplica :" "NÃO SE APLICA :" "nao se aplica :" "não se aplica -" "NAO SE APLICA -" "não se aplica — " "não se aplica: ..." "não se aplica" "não  se   aplica :" "não se aplica: n/a"; do
  for it in "${ITENS[@]}"; do k=$((k + 1)); seg "$T/m$k" "$it" "$forma"; espera 1 "'$forma' sem motivo em $it" "$T/m$k" --estrito; done
done
k=0
for forma in "não se aplica: sem processamento de dados" "NÃO SE APLICA : sem dados pessoais" "nao se aplica - sem segredo" "Não se aplica, pois não há log" "não se aplica — fora do escopo"; do
  for it in "${ITENS[@]}"; do k=$((k + 1)); seg "$T/p$k" "$it" "$forma"; espera 0 "'$forma' com motivo em $it" "$T/p$k" --estrito; done
done
seg "$T/pl" Logs "nao se aplicaxyz"; espera 1 "'nao se aplicaxyz' não é a forma certa" "$T/pl"
# índice: só link no começo do item de lista ou da linha de tabela, com destino exato
idx() {  # idx <dir> <conteúdo do README>
  adr "$1" 0001-a.md; printf '%s\n' "$2" > "$1/README.md"
}
idx "$T/i1" '- [a](0001-a.md) — x';                       espera 0 "índice normal" "$T/i1" --estrito
idx "$T/i2" '- [a](<0001-a.md>) — x';                     espera 0 "índice com <>" "$T/i2" --estrito
idx "$T/i3" '<!-- [a](<0001-a.md>) -->';                  espera 1 "índice só em comentário (com <>)" "$T/i3" --estrito
idx "$T/i4" '<!-- [a](0001-a.md) -->';                    espera 1 "índice só em comentário" "$T/i4" --estrito
idx "$T/i5" "<!--
[a](0001-a.md)
-->";                                                      espera 1 "índice em comentário de várias linhas" "$T/i5" --estrito
idx "$T/i6" 'Texto solto (<0001-a.md>)';                  espera 1 "texto solto com <>" "$T/i6" --estrito
idx "$T/i7" 'Texto solto (0001-a.md)';                    espera 1 "texto solto" "$T/i7" --estrito
idx "$T/i8" '[outro](prefix(0001-a.md).bak)';             espera 1 "destino com prefixo e sufixo" "$T/i8" --estrito
idx "$T/i9" '[outro](0001-a.md.bak) [x](x0001-a.md)';     espera 1 "sufixo/prefixo colados" "$T/i9" --estrito

adr "$T/il" 0001-a.md; echo 'sem formato' > "$T/il/antigo.md"; printf 'antigo.md 5\n' > "$T/il/LEGADO"
printf '%s\n' '- [a](0001-a.md)' '<!-- [x](antigo.md) -->' > "$T/il/README.md"; espera 1 "legado só em comentário no índice" "$T/il" --estrito
printf '%s\n' '- [a](0001-a.md)' 'Texto (antigo.md)' > "$T/il/README.md"; espera 1 "legado em texto solto no índice" "$T/il"
printf '%s\n' '- [a](0001-a.md)' '- [x](antigo.md)' > "$T/il/README.md"; espera 0 "legado com link exato" "$T/il" --estrito
# Substitui: lista lida sem glob; lista válida com espaço depois da vírgula
adr "$T/gl" 0001-a.md; adr "$T/gl" 0002-b.md sb=ADR-0001; adr "$T/gl" 0003-c.md 'sb=ADR-*'
espera 1 "Substitui: ADR-* (sem glob)" "$T/gl"
mkdir -p "$T/glcwd" && : > "$T/glcwd/ADR-0002"
total=$((total + 1)); if (cd "$T/glcwd" && ! bash "$CHK" "$T/gl" > /dev/null 2>&1); then echo "ok   Substitui: ADR-* com arquivo homônimo no cwd"; else echo "FALHA Substitui: ADR-* expandido pelo shell"; falhas=$((falhas + 1)); fi
adr "$T/sl" 0001-a.md; adr "$T/sl" 0002-b.md; adr "$T/sl" 0003-c.md 'sb=ADR-0001, ADR-0002'; espera 0 "Substitui: ADR-0001, ADR-0002" "$T/sl" --estrito
adr "$T/sl2" 0001-a.md; adr "$T/sl2" 0002-b.md 'sb=ADR-0001 ADR-0001'; espera 1 "Substitui separado por espaço" "$T/sl2"
adr "$T/sl3" 0001-a.md; adr "$T/sl3" 0002-b.md 'sb=ADR-0001,,'; espera 1 "Substitui com itens vazios" "$T/sl3"
# legado sem número no nome: segunda coluna em LEGADO
lg() {  # lg <dir> <linha do LEGADO> <arquivo legado>
  adr "$1" 0001-a.md; adr "$1" 0006-f.md; echo 'sem formato' > "$1/$3"; printf '%s\n' "$2" > "$1/LEGADO"; echo "- [x](<$3>)" >> "$1/README.md"
}
lg "$T/l1" 'adr-007.md' adr-007.md;       espera 1 "legado sem número e sem coluna" "$T/l1"
total=$((total + 1)); if ! bash "$CHK" "$T/l1" --proximo > /dev/null 2>&1; then echo "ok   --proximo falha com legado sem número"; else echo "FALHA --proximo ignorou legado sem número"; falhas=$((falhas + 1)); fi
lg "$T/l2" 'adr-007.md 7' adr-007.md;     espera 0 "legado com coluna de número" "$T/l2" --estrito
total=$((total + 1)); if [ "$(bash "$CHK" "$T/l2" --proximo)" = 0008 ]; then echo "ok   --proximo conta o legado numerado na coluna"; else echo "FALHA --proximo com legado numerado"; falhas=$((falhas + 1)); fi
lg "$T/l3" 'adr-007.md 7' adr-007.md; adr "$T/l3" 0007-c.md; espera 1 "ADR 0007 duplicando legado numerado" "$T/l3" --estrito
lg "$T/l4" '003-nome.md' 003-nome.md;     espera 0 "legado do tipo 003-nome.md" "$T/l4" --estrito
lg "$T/l5" 'sem prefixo.md   12  # nota' 'sem prefixo.md'; espera 0 "legado com espaço, coluna e comentário" "$T/l5"
# --- rodada 7: regras estreitas, recusa o que não reconhece ---
saida() {  # saida <trecho> <dir> [flags]: o check falha (1) e a saída contém o trecho
  local t=$1 d=$2; shift 2; bash "$CHK" "$d" "$@" > "$T/out" 2>&1; local rc=$?
  [ "$rc" = 1 ] && grep -qF -- "$t" "$T/out"
}
espera_msg() {  # espera_msg <trecho> <descrição> <dir> [flags]
  local t=$1 desc=$2; shift 2; assere "$desc" saida "$t" "$@"
}
# índice: comentário HTML é erro em todos os modos (inclusive entre crases) e o índice pede para tirá-lo
idx "$T/c1" '<!-- nota --> - [a](0001-a.md)';             espera_msg "comentário HTML" "comentário HTML no índice (estrito)" "$T/c1" --estrito
espera_msg "tire o comentário" "comentário HTML no índice (normal)" "$T/c1"
assere "comentário HTML no índice (--proximo)" saida "comentário HTML" "$T/c1" --proximo
assere "comentário HTML no índice (--vencidos)" saida "comentário HTML" "$T/c1" --vencidos
# shellcheck disable=SC2016  # crases literais na fixture de índice
idx "$T/c2" '`<!--`

[a](0001-a.md)';                                           espera_msg "comentário HTML" "<!-- entre crases antes de link válido" "$T/c2" --estrito
# índice: formato fixo de linha; o link é o primeiro conteúdo do item de lista ou da primeira célula
# shellcheck disable=SC2016  # crases literais nas fixtures de índice
{
idx "$T/k1" 'Texto ](0001-a.md)';                         espera 1 "'](arquivo)' sem abertura de rótulo" "$T/k1" --estrito
idx "$T/k2" 'veja `[a](0001-a.md)` aqui';                 espera 1 "link só entre crases" "$T/k2" --estrito
idx "$T/k6" '`código` e [a](0001-a.md)';                  espera 1 "link depois de código na linha" "$T/k6" --estrito
idx "$T/k7" '| ADR | Título |
|---|---|
| [0001](0001-a.md) | x |';                              espera 0 "índice em tabela" "$T/k7" --estrito
idx "$T/k8" '[x](outro.md) e [a](<0001-a.md>) e [b](0001-a.md)'; espera 1 "links soltos numa frase" "$T/k8" --estrito
idx "$T/k9" '- [a](./0001-a.md)';                         espera 1 "destino com ./ não é aceito" "$T/k9" --estrito
idx "$T/k10" '- [a](0001-a.md#x)
- [b](0001-a.md "t")';                                    espera 1 "âncora e título não são aceitos" "$T/k10" --estrito
idx "$T/f1" '[outro](other.md) e texto ](0001-a.md)';     espera 1 "'](arquivo)' depois de link para outro arquivo" "$T/f1" --estrito
idx "$T/f2" '- [outro](other.md) e texto ](0001-a.md)';   espera 1 "o mesmo em item de lista" "$T/f2" --estrito
idx "$T/f3" '``[a](0001-a.md)``';                         espera 1 "link só entre duas crases" "$T/f3" --estrito
idx "$T/f4" '- ``[a](0001-a.md)``';                       espera 1 "item de lista com link entre duas crases" "$T/f4" --estrito
idx "$T/f5" '- [`a](0001-a.md)`';                         espera 1 "rótulo com crase" "$T/f5" --estrito
idx "$T/f6" '- [a [b](0001-a.md)';                        espera 1 "rótulo com colchete" "$T/f6" --estrito
idx "$T/f7" '- veja [a](0001-a.md)';                      espera 1 "link no meio da frase do item" "$T/f7" --estrito
idx "$T/f8" '| x | [a](0001-a.md) |';                     espera 1 "link na segunda célula" "$T/f8" --estrito
idx "$T/f9" '    - [a](0001-a.md)';                       espera 1 "link recuado com quatro espaços" "$T/f9" --estrito
idx "$T/f10" $'\t- [a](0001-a.md)';                       espera 1 "link recuado com tab" "$T/f10" --estrito
idx "$T/f11" '-     [a](0001-a.md)';                      espera 1 "cinco espaços depois do marcador (código)" "$T/f11" --estrito
idx "$T/f12" '   * [a](0001-a.md): x';                    espera 0 "lista com * e até três espaços" "$T/f12" --estrito
idx "$T/f13" '|[a](<0001-a.md>)|x|';                      espera 0 "tabela sem espaços, com <>" "$T/f13" --estrito
idx "$T/f14" $'- [a](0001-a.md)\r';                       espera 0 "índice CRLF" "$T/f14" --estrito
idx "$T/f15" '- [a](0001xa.md)';                          espera 1 "ponto do nome é literal" "$T/f15" --estrito
# cerca de código no índice é erro em todos os modos, esteja o link dentro ou fora dela
idx "$T/b1" '````
```
- [a](0001-a.md)
````'
idx "$T/b2" '~~~
- [a](0001-a.md)
~~~'
idx "$T/b3" '- [a](0001-a.md)

  ```sh
  exemplo
  ```'
idx "$T/b4" '```
- [a](0001-a.md)
```'
}
for c in "b1:quatro crases, três dentro" "b2:tis" "b3:recuada, com link válido fora" "b4:crases triplas"; do
  for m in --estrito --proximo --vencidos; do espera_msg "tire a cerca" "cerca de código (${c#*:}; $m)" "$T/${c%%:*}" "$m"; done
done
# ADR não listado: a mensagem traz a linha a colar, e a linha colada passa
cola() {  # cola <linha esperada> <dir>: o erro termina com a linha; colada no índice, o check passa
  saida "a linha: $1" "$2" --estrito || return 1
  sed -n 's/^ERRO .* a linha: //p' "$T/out" >> "$2/README.md"; bash "$CHK" "$2" --estrito > "$T/out" 2>&1
}
adr "$T/n1" 0001-a.md; adr "$T/n1" 0002-b.md "ti=Usa [x] e \`y\`"; echo '- [a](0001-a.md) e [b](0002-b.md)' > "$T/n1/README.md"
espera_msg "ERRO 0002-b.md: ausente do índice" "dois ADRs na mesma linha: só o primeiro conta" "$T/n1" --estrito
assere "linha a colar, com título sem colchete nem crase" cola '- [0002 Usa x e y](0002-b.md)' "$T/n1"
adr "$T/n2" 0001-a.md; echo x > "$T/n2/antigo com espaço.md"; echo 'antigo com espaço.md 9' > "$T/n2/LEGADO"
assere "linha a colar de legado com espaço no nome" cola '- [antigo com espaço](<antigo com espaço.md>)' "$T/n2"
echo x > "$T/n2/[].md"; echo '[].md 8' >> "$T/n2/LEGADO"
assere "linha a colar com rótulo substituto (nome só de colchetes)" cola '- [ADR](<[].md>)' "$T/n2"
adr "$T/n3" 0001-a.md "ti=Evitar <!-- em C:\\"; echo '# Índice' > "$T/n3/README.md"
assere "linha a colar, com título sem marcador HTML nem barra invertida" cola '- [0001 Evitar !-- em C:](0001-a.md)' "$T/n3"
# LEGADO validado antes de qualquer modo
lgm() {  # lgm <dir> <linha(s) do LEGADO> <arquivos legados...>: 0001, 0006 e os legados
  local d=$1 l=$2; shift 2; adr "$d" 0001-a.md; adr "$d" 0006-f.md
  for a in "$@"; do echo 'sem formato' > "$d/$a"; echo "- [x](<$a>)" >> "$d/README.md"; done
  printf '%b\n' "$l" > "$d/LEGADO"
}
lgm "$T/g1" '007-antigo.md 6' 007-antigo.md
for m in --estrito --proximo --vencidos; do espera_msg "remova a coluna" "coluna conflitante com o nome ($m)" "$T/g1" "$m"; done
lgm "$T/g2" 'adr-007.md 7\nadr-007.md 12' adr-007.md
for m in --estrito --proximo --vencidos; do espera_msg "mais de uma vez" "coluna repetida ($m)" "$T/g2" "$m"; done
lgm "$T/g2b" 'adr-007.md 7\nadr-007.md' adr-007.md; espera_msg "mais de uma vez" "arquivo repetido sem coluna" "$T/g2b" --proximo
for v in 0 10000 "$(printf '7%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21)" -1 abc 1.5; do
  lgm "$T/g3" "old.md $v" old.md
  for m in --estrito --proximo --vencidos; do assere "coluna '$v' ($m)" saida "ERRO LEGADO" "$T/g3" "$m"; done
done
lgm "$T/g4" 'old.md 7\nfantasma.md 8' old.md; espera_msg "não existe" "linha sem arquivo existente" "$T/g4" --proximo
lgm "$T/g4b" 'old.md 9999' old.md; espera 0 "coluna 9999 (limite)" "$T/g4b" --estrito
assere "--proximo com 9999 ocupado é erro" saida "9999 já está em uso" "$T/g4b" --proximo
lgm "$T/g4d" 'old.md 9998' old.md
assere "--proximo com 9998 ocupado dá 9999" test "$(bash "$CHK" "$T/g4d" --proximo)" = 9999
lgm "$T/g4c" 'old.md 0007' old.md; espera 0 "coluna com zeros à esquerda" "$T/g4c" --estrito
total=$((total + 1)); if [ "$(bash "$CHK" "$T/g4c" --proximo)" = 0008 ]; then echo "ok   --proximo com coluna 0007"; else echo "FALHA --proximo com coluna 0007"; falhas=$((falhas + 1)); fi
lgm "$T/g5" 'adr-a.md 7\nadr-b.md 7' adr-a.md adr-b.md; espera 0 "dois legados com o mesmo número (histórico)" "$T/g5" --estrito
lgm "$T/g6" '003-nome.md' 003-nome.md;                    espera 0 "legado 003-nome.md" "$T/g6" --estrito
lgm "$T/g7" 'adr-007.md 7' adr-007.md;                    espera 0 "legado adr-007.md 7" "$T/g7" --estrito
lgm "$T/g8" '1abc.md' 1abc.md;                            espera_msg "NNN-" "nome começa por dígitos sem NNN-" "$T/g8" --proximo
# N3: instalação do hook não sobrescreve hook existente (trecho do README, em repositório temporário)
# shellcheck disable=SC2016  # o trecho é executado depois, em outro shell
inst='H=$(git rev-parse --git-path hooks); if [ -e "$H/pre-push" ]; then echo RECUSADO; else mkdir -p "$H" && printf "#!/usr/bin/env bash\nexec true\n" > "$H/pre-push" && echo INSTALADO; fi'
git init -q "$T/rh"; mkdir -p "$T/rh/.git/hooks"; echo "# meu hook" > "$T/rh/.git/hooks/pre-push"
total=$((total + 1))
if [ "$(cd "$T/rh" && bash -c "$inst")" = RECUSADO ] && grep -q "meu hook" "$T/rh/.git/hooks/pre-push"; then echo "ok   hook existente preservado"; else echo "FALHA hook existente sobrescrito"; falhas=$((falhas + 1)); fi
git init -q "$T/rh2"; rm -f "$T/rh2/.git/hooks/pre-push"; git -C "$T/rh2" config core.hooksPath "$T/rh2/meus-hooks"
total=$((total + 1))
if [ "$(cd "$T/rh2" && bash -c "$inst")" = INSTALADO ] && [ -f "$T/rh2/meus-hooks/pre-push" ]; then echo "ok   instala em core.hooksPath"; else echo "FALHA core.hooksPath"; falhas=$((falhas + 1)); fi
# comentário HTML em linha de campo/item de Segurança é erro (falha fechado)
adr "$T/og" 0001-a.md rk=alto "dp=Owner (<!-- nota --> pendente <!-- nota -->)"; espera 1 "owner-greedy (estrito)" "$T/og" --estrito
adr "$T/sg" 0001-a.md "sb=nenhum <!-- nota --> ADR-0099 <!-- nota -->"; espera 1 "sub-greedy (estrito)" "$T/sg" --estrito
adr "$T/sec" 0001-a.md; sed -i.bak 's#^- \*\*Logs:\*\*.*#- **Logs:** não se aplica: <!-- nota --> teste de documento <!-- nota -->#' "$T/sec/0001-a.md"; rm -f "$T/sec/0001-a.md.bak"
espera 1 "security-greedy" "$T/sec" --estrito
adr "$T/se" 0001-a.md; sed -i.bak 's#^- \*\*Logs:\*\*.*#- **Logs:** <!-- só comentário -->#' "$T/se/0001-a.md"; rm -f "$T/se/0001-a.md.bak"
espera 1 "security-empty (só comentário)" "$T/se"
adr "$T/sbe" 0001-a.md "sb=<!-- só comentário -->"; espera 1 "sub-empty (só comentário)" "$T/sbe"
adr "$T/re" 0001-a.md "dp=<!-- só comentário -->"; espera 1 "required-empty (só comentário)" "$T/re"
total=$((total + 1))
if [ "$(bash "$CHK" "$T/ok" --proximo)" = 0002 ]; then echo "ok   --proximo"; else echo "FALHA --proximo"; falhas=$((falhas + 1)); fi
echo; echo "$((total - falhas))/$total cenários ok"; [ $falhas -eq 0 ]
