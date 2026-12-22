#!/usr/bin/env bash
# Diagnóstico somente leitura no Android via adb. Não altera o aparelho nem o DNS.
# Uso: diagnostico-android.sh exemplo.com.br
# curl do adb shell sai fora da VPN do navegador. Teste no navegador, com VPN
# que marca ::/0 como unreachable, pode dar falso negativo.

set -u

usage() {
  echo "uso: diagnostico-android.sh <apex>   exemplo: diagnostico-android.sh exemplo.com.br" >&2
  exit 2
}

apex="${1:-}"
[[ -n "$apex" ]] || usage
apex="${apex#https://}"
apex="${apex#http://}"
apex="${apex%%/*}"
apex="${apex#www.}"

if ! command -v adb >/dev/null 2>&1; then
  echo "faltando: adb"
  echo "Nada foi alterado."
  exit 1
fi

if ! adb get-state >/dev/null 2>&1; then
  echo "adb sem aparelho em estado device. Nada foi alterado."
  exit 1
fi

if ! command -v dig >/dev/null 2>&1; then
  echo "faltando: dig no computador. DNS fica não verificado."
else
  echo "== ns $apex (dns no computador; o aparelho pode não ter dig) =="
  echo "-- sistema --"
  dig +short NS "$apex"
  echo "-- 1.1.1.1 --"
  dig +short @1.1.1.1 NS "$apex"
  for host in "$apex" "www.$apex"; do
    echo "== dns $host =="
    for tipo in A AAAA CNAME TXT; do
      echo "-- $tipo sistema --"
      dig +short "$tipo" "$host"
      echo "-- $tipo 1.1.1.1 --"
      dig +short @1.1.1.1 "$tipo" "$host"
    done
  done
fi

echo "== ipv6 global do aparelho =="
adb shell ip -6 addr show scope global 2>/dev/null || echo "não verificado: ip -6 addr no aparelho"
echo "IPv6 global: endereço que começa com 2 ou 3."

if ! adb shell curl --version >/dev/null 2>&1; then
  echo "faltando: curl no aparelho. HTTPS fica não verificado."
  exit 1
fi

http_one() {
  local host="$1" mode="$2" flag="$3"
  local out
  if [[ -n "$flag" ]]; then
    out="$(adb shell curl "$flag" -sS -o /dev/null --max-time 15 \
      -w "http_code=%{http_code} remote_ip=%{remote_ip} ssl_verify_result=%{ssl_verify_result} time=%{time_total}" \
      "https://${host}/" 2>&1)" || true
  else
    out="$(adb shell curl -sS -o /dev/null --max-time 15 \
      -w "http_code=%{http_code} remote_ip=%{remote_ip} ssl_verify_result=%{ssl_verify_result} time=%{time_total}" \
      "https://${host}/" 2>&1)" || true
  fi
  echo "curl $mode $host: $out"
}

for host in "$apex" "www.$apex"; do
  echo "== https $host (adb shell curl) =="
  http_one "$host" auto ""
  http_one "$host" ipv4 "-4"
  http_one "$host" ipv6 "-6"
done

echo "Se o navegador falhar e o adb shell curl abrir, suspeite da VPN do navegador antes de mudar DNS."
