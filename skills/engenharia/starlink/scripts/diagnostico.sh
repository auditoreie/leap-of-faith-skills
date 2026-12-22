#!/usr/bin/env bash
# Diagnóstico somente leitura: DNS e HTTPS, IPv4 e IPv6. Não altera nada.
# Uso: diagnostico.sh exemplo.com.br

set -u

usage() {
  echo "uso: diagnostico.sh <apex>   exemplo: diagnostico.sh exemplo.com.br" >&2
  exit 2
}

apex="${1:-}"
[[ -n "$apex" ]] || usage
apex="${apex#https://}"
apex="${apex#http://}"
apex="${apex%%/*}"
apex="${apex#www.}"

missing=0
for bin in dig curl; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "faltando: $bin"
    missing=1
  fi
done
if [[ "$missing" -eq 1 ]]; then
  echo "Instale o que faltou e rode de novo. Nada foi alterado."
  exit 1
fi

echo "== ipv6 global =="
if command -v ip >/dev/null 2>&1; then
  ip -6 addr show scope global 2>/dev/null | awk '/inet6 [23]/ { print }' || echo "não verificado: ip -6 falhou"
elif command -v ifconfig >/dev/null 2>&1; then
  ifconfig | awk '/inet6 [23]/ { print }'
else
  echo "não verificado: sem ip nem ifconfig"
fi
echo "IPv6 global: endereço que começa com 2 ou 3. Sem essa linha, o aparelho não mostrou IPv6 global."

dns_one() {
  local host="$1" server="$2" label="$3" tipo="$4"
  echo "-- $host $tipo $label --"
  local ans
  if [[ -n "$server" ]]; then
    ans="$(dig +short @"$server" "$tipo" "$host")"
  else
    ans="$(dig +short "$tipo" "$host")"
  fi
  if [[ -z "$ans" ]]; then
    echo "sem resposta"
  else
    printf '%s\n' "$ans"
  fi
}

http_one() {
  local host="$1" mode="$2"
  local out=""
  if [[ "$mode" == "auto" ]]; then
    out="$(curl -sS -o /dev/null --max-time 15 \
      -w "http_code=%{http_code} remote_ip=%{remote_ip} ssl_verify_result=%{ssl_verify_result} time=%{time_total}" \
      "https://${host}/" 2>&1)" || true
  elif [[ "$mode" == "ipv4" ]]; then
    out="$(curl -4 -sS -o /dev/null --max-time 15 \
      -w "http_code=%{http_code} remote_ip=%{remote_ip} ssl_verify_result=%{ssl_verify_result} time=%{time_total}" \
      "https://${host}/" 2>&1)" || true
  else
    out="$(curl -6 -sS -o /dev/null --max-time 15 \
      -w "http_code=%{http_code} remote_ip=%{remote_ip} ssl_verify_result=%{ssl_verify_result} time=%{time_total}" \
      "https://${host}/" 2>&1)" || true
  fi
  echo "curl $mode $host: $out"
}

echo "== ns $apex =="
dns_one "$apex" "" "sistema" NS
dns_one "$apex" "1.1.1.1" "1.1.1.1" NS

for host in "$apex" "www.$apex"; do
  echo "== host $host =="
  for tipo in A AAAA CNAME TXT; do
    dns_one "$host" "" "sistema" "$tipo"
    dns_one "$host" "1.1.1.1" "1.1.1.1" "$tipo"
  done
  http_one "$host" auto
  http_one "$host" ipv4
  http_one "$host" ipv6
done
