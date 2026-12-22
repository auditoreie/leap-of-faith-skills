# Correção e rollback

Leia só quando o diagnóstico já rodou e o dono da zona vai decidir. Nada aqui se executa sem o ok dele.

Antes de mudar, guarde a saída do script: tipo, nome, valor, TTL e, na Cloudflare, se a nuvem está cinza ou laranja. Esse texto é o rollback.

Nunca apague o TXT `hosting-site=<site_id>`. A doc oficial manda mantê-lo para o Hosting saber qual site servir e para emitir e renovar o certificado: https://firebase.google.com/docs/hosting/custom-domain (página atualizada em 2026-12-18 UTC, aberta em 2026-12-22).

A mesma página manda copiar os registros que o assistente do console mostrar, e diz que A, AAAA ou CNAME conflitantes impedem o certificado. O fluxo rápido manda remover AAAA. O fluxo avançado manda adicionar A e AAAA. Confira o valor no assistente antes de gravar. Console: https://console.firebase.google.com/

O AAAA que respondeu nas medições foi `2620:0:890::100`. Esse valor não está impresso na página oficial aberta em 2026-12-22. Se o assistente mostrar outro, vale o assistente.

## Mínimo

Cobre quem tem IPv6 funcional.

- Apex ou host sem AAAA: publique o AAAA que o assistente mostrar. Nas medições, esse endereço foi `2620:0:890::100`.
- Subdomínio: CNAME para `<site>.web.app`, se o assistente pedir CNAME. Exemplo: `www.exemplo.com.br` → `exemplo-site.web.app`.
- Nuvem cinza, se a zona estiver na Cloudflare. Registro DNS-only devolve o IP de origem: https://developers.cloudflare.com/dns/proxy-status/

Risco: visitante sem IPv6 funcional continua dependendo do IPv4. No navegador Windows medido em 2026-12-18, AAAA sozinho não bastou para todo mundo.

## Caminho A — IPv4 sem proxy

Cobre visitante só-IPv4, sem colocar proxy na frente.

- No apex: A `151.101.1.195` e A `151.101.65.195`, mais o AAAA conferido no assistente.
- `www`: CNAME para o apex.
- Nuvem cinza. Na Cloudflare, se um A ou AAAA do mesmo nome estiver proxied, os outros do mesmo nome também passam a ser tratados como proxied: https://developers.cloudflare.com/dns/proxy-status/

Risco: `151.101.1.195` e `151.101.65.195` não estão na doc oficial aberta em 2026-12-22. Aparecem num fio de 2017 do fórum: https://groups.google.com/g/firebase-talk/c/CRZB1jFA97s . Em 2026-12-17, com `--resolve`, esses dois endereços serviram HTTPS com certificado válido pela Starlink. A doc oficial manda apontar para os IPs do assistente, e o exemplo de A que ela imprime é `199.36.158.100`. Esses IPs de fórum podem atrapalhar a emissão ou a renovação do certificado, ou o Google pode deixar de usá-los. Depois da mudança, confira o certificado no navegador. Confira de novo antes do vencimento.

A doc de renovação diz para manter o TXT `hosting-site` e os registros A apontando para o Firebase Hosting. Trocar o A padrão é desvio dessa frase. Por isso o certificado entra na verificação.

## Caminho B — proxy da Cloudflare

Nuvem laranja no A, AAAA ou CNAME que serve o site. SSL em Full (strict): a Cloudflare valida o certificado da origem. Doc do modo: https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/ . Painel: https://dash.cloudflare.com/ → o domínio → SSL/TLS.

Com proxy, a consulta DNS recebe IP anycast da Cloudflare, não o IP de origem: https://developers.cloudflare.com/dns/proxy-status/

Risco: a doc do Firebase manda manter os A apontando para o Hosting para renovar o certificado. Com proxy ligado, o visitante não resolve esse A. A renovação do certificado do Firebase com proxy ligado não está confirmada nas páginas abertas em 2026-12-22. TXT não passa pelo proxy; mesmo assim, não apague `hosting-site`.

## Depois da mudança

Espere o TTL. Rode o mesmo script na mesma rede. Confira apex e `www`, `curl -4` e `curl -6`, e o certificado.

## Rollback

Restaure cada registro anotado antes da mudança: mesmos tipos, nomes e valores, e a mesma nuvem cinza ou laranja. Não recrie o TXT `hosting-site` com outro valor. Rode o script de novo e compare com a saída guardada.
