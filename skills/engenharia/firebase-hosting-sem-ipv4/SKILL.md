---
name: firebase-hosting-sem-ipv4
description: Diagnostica e orienta a correção de site no Firebase Hosting que não abre pela Starlink, ou por outra rede com IPv4 ruim até 199.36.158.0/24, e abre em outras redes. Mede DNS e HTTPS em IPv4 e IPv6, só leitura, e só descreve mudança de DNS depois do ok do dono da zona. Use quando o usuário disser "site não abre na Starlink", "Firebase Hosting timeout", "199.36.158.100 não responde", "firebase hosting sem ipv4", "/firebase-hosting-sem-ipv4", "Firebase site won't open on Starlink". NÃO use para publicar o site, para ligar domínio do zero sem sintoma de rede, nem para queda do site em todas as redes.
---

# firebase-hosting-sem-ipv4

Site no Firebase Hosting que falha só numa rede com IPv4 ruim até o A padrão `199.36.158.100`. O diagnóstico é só leitura. A correção de DNS fica com o dono da zona.

**Argumento:** `$ARGUMENTS` — o apex, por exemplo `exemplo.com.br`. Vazio → pergunte o domínio. Não invente o host.

`<skill-dir>` é a pasta desta `SKILL.md`. Rode o diagnóstico na rede em que o site falha.

## Token discipline

- Rode o script da plataforma. Não refaça `dig` e `curl` à mão se o script rodou.
- Leia `references/leitura.md` só para classificar a saída.
- Leia `references/correcao.md` só depois do diagnóstico, e só se o dono da zona for corrigir.
- Leia `references/fontes.md` só para citar origem. Leia `references/casos.md` só se pedirem os casos medidos.
- Não abra o console, a zona DNS nem o Firebase nesta skill além do que o passo pedir para conferir.

## Safe-mode

- Diagnóstico não altera DNS, Cloudflare, Firebase nem o aparelho.
- Não apague o TXT `hosting-site=<site_id>`.
- Não aponte o domínio para `199.36.158.101`.
- Mudança de registro só com ok explícito do dono da zona, e só depois de anotar o estado anterior.
- Não desligue VPN, proxy ou proteção do aparelho sem pedido. No Android com VPN que cobre o navegador, o teste do navegador pode dar falso negativo.

## Fallback

- Sem `dig`, `curl`, `curl.exe` ou `adb`: diga o binário que faltou e rode o que der. O que não rodou fica "não verificado".
- `curl -6` falhou e o aparelho não tem IPv6 global: registre isso. Não trate como prova de que o AAAA está errado.
- DNS do sistema e `1.1.1.1` divergem: mostre os dois. Não escolha um em silêncio.
- Página oficial inacessível: não cite valor de IP como se tivesse conferido o assistente. Peça o valor que o console mostra.

## Passos

1. **Confirmar o sintoma.** O site abre em outra rede e falha na Starlink, ou em rede parecida. Se falha em todas as redes, pare: isto não é o caso desta skill.

2. **Diagnosticar, só leitura.**
   - Mac ou Linux: `bash <skill-dir>/scripts/diagnostico.sh exemplo.com.br`
   - Windows: `powershell -File <skill-dir>/scripts/diagnostico.ps1 exemplo.com.br` (usa `curl.exe`)
   - Android: `bash <skill-dir>/scripts/diagnostico-android.sh exemplo.com.br`
   O script consulta apex e `www`: A, AAAA, CNAME e NS no resolvedor do sistema e em `1.1.1.1`; `curl` automático, `-4` e `-6` com `http_code`, `remote_ip`, `ssl_verify_result` e tempo; e o IPv6 global do aparelho. Guarde a saída inteira: ela é o estado anterior.

3. **Ler.** Classifique com a tabela de `references/leitura.md`. Hipótese fica marcada como hipótese.

4. **Corrigir só com ok.** Leia `references/correcao.md`. Mostre o caminho mínimo, o caminho A e o caminho B, com o risco de cada um. Espere o ok do dono da zona antes de qualquer alteração. Confira no assistente do console o AAAA ou o CNAME que ele pedir: https://console.firebase.google.com/ e a doc https://firebase.google.com/docs/hosting/custom-domain

5. **Verificar e, se preciso, voltar.** Rode o mesmo script na mesma rede. Se piorou, restaure os registros anotados no passo 2. TXT `hosting-site` permanece.

## Output

```
Rede: <Starlink|outra> · aparelho: <Mac|Windows|Android> · IPv6 global: <sim|não|não verificado>
Hosts: exemplo.com.br, www.exemplo.com.br
DNS: A=<...> AAAA=<...> CNAME=<...> NS=<sistema / 1.1.1.1>
HTTPS: auto=<código, ip, ssl, tempo> · -4=<...> · -6=<...>
Leitura: <linha da tabela>
Correção: <não pedida|mínimo|A|B> · ok do dono: <sim|não> · TXT hosting-site: <presente|ausente|não verificado>
Não verificado: <item — motivo> | nada
Próximo passo: <rodar de novo após o TTL|rollback|nada>
```
