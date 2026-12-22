# Leitura do diagnóstico

Leia só depois de rodar o script. Os fatos abaixo foram medidos; o que não foi medido está marcado.

## Tabela

| O que o DNS mostra | O que a medição viu na Starlink |
|---|---|
| A só `199.36.158.100`, sem AAAA | Não abriu em IPv4 nem em IPv6. |
| A `199.36.158.100` e AAAA publicado | Abriu só em IPv6. Aparelho ou navegador sem IPv6 funcional depende do IPv4. |
| A `151.101.1.195` e `151.101.65.195`, com AAAA | Abriu em IPv4 e em IPv6. |

`curl -4` com timeout e `remote_ip` vazio, no host cujo A é `199.36.158.100`, combina com a primeira ou a segunda linha. `curl -6` com `http_code` 200 ou 301 e `remote_ip` `2620:0:890::100` combina com AAAA publicado e IPv6 global no aparelho.

`http_code` `000` quer dizer que a requisição não terminou. Nesse caso `ssl_verify_result` não prova certificado válido. `ssl_verify_result` diferente de `0` com HTTP que respondeu: o certificado não validou. Não trate como sucesso.

Consulta DNS sem linha de resposta: o script imprime `sem resposta`. Isso pode ser registro ausente. Não invente o valor.

## IPv6 do aparelho

Sem endereço IPv6 global, `curl -6` falhar não prova que o AAAA está errado. AAAA sozinho não cobre visitante sem IPv6 funcional.

## Android e VPN

No aparelho de teste, uma VPN de proteção colocou `::/0` como unreachable nos navegadores que ela cobre. O teste no navegador deu falso negativo. O `adb shell curl` saiu fora dessa VPN. Com a proteção desligada, o navegador volta a ser um teste válido. Não desligue a proteção sem pedido.

## O que não usar como alvo

`199.36.158.101` aceitou TCP e resetou o TLS. Não serve de destino do site.

## Hipótese

Não verificado: o iPhone abre porque a Retransmissão Privada do iCloud tira o Safari do IPv4 da Starlink. Não use isso como causa fechada.
