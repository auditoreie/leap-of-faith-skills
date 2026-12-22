# Fontes

Separadas por origem. Página oficial só entra aqui depois de aberta.

## Oficial

Abertas em 2026-12-22:

- Firebase Hosting, domínio personalizado: https://firebase.google.com/docs/hosting/custom-domain — atualizada em 2026-12-18 UTC. Exemplo de A `199.36.158.100`. Pede para copiar os registros do assistente. TXT `hosting-site=<site_id>` fica. A, AAAA ou CNAME conflitantes atrapalham o certificado. Fluxo rápido manda remover AAAA. Fluxo avançado manda adicionar A e AAAA. Renovação: manter o TXT `hosting-site` e os A apontando para o Hosting. Essa página não imprime `2620:0:890::100`, `151.101.1.195` nem `151.101.65.195`.
- Cloudflare, proxy: https://developers.cloudflare.com/dns/proxy-status/ — proxied responde com IP anycast; DNS-only responde com o IP de origem; só A, AAAA e CNAME podem ser proxied; TXT fica DNS-only; um registro proxied no mesmo nome faz os outros A/AAAA serem tratados como proxied.
- Cloudflare, Full (strict): https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/ — valida o certificado da origem.

Console, para conferir o assistente, sem ter sido usado para alterar nada nesta skill: https://console.firebase.google.com/ e https://dash.cloudflare.com/

## Comunidade

Aberta em 2026-12-22:

- https://groups.google.com/g/firebase-talk/c/CRZB1jFA97s — fio de agosto de 2017. A resposta cita A `151.101.1.195` e `151.101.65.195`. Não é a doc atual.

## Medição própria

- 2026-11-24, Mac na Starlink: `curl` IPv4 até `199.36.158.100` deu timeout; IPv6 `2620:0:890::100` respondeu.
- 2026-12-17, Windows na Starlink: o mesmo padrão, IPv4 `199.36.158.100` em timeout e IPv6 `2620:0:890::100` respondendo.
- 2026-12-17, Android na Starlink, `curl` pelo `adb shell`: ver `references/casos.md`.
- 2026-12-17, Android na Starlink, `--resolve`: `151.101.1.195` e `151.101.65.195` serviram HTTPS com certificado válido.
- 2026-12-18, navegador no Windows: dos sites testados, só um abriu. Aparelho sem IPv6 funcional depende do IPv4.
- `199.36.158.101`: TCP conectou e o TLS resetou. Não é alvo.

Hipótese não verificada: iPhone abre porque a Retransmissão Privada do iCloud tira o Safari do IPv4 da Starlink.
