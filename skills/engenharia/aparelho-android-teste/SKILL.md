---
name: aparelho-android-teste
description: Prepara e opera um Android físico Xiaomi/HyperOS sem chip como aparelho de teste dos bots — instala APK pelo MediaStore e pelo instalador (toque final humano), liga a Acessibilidade de app fora da loja, controla a tela pelo app auxiliar Toque (toque por gesto, conferência por captura), abre telas dos Ajustes limpas e separa no logcat os toques humanos dos do Toque. Use quando o usuário disser "testar no aparelho físico", "usar o Poco/Xiaomi de teste", "instalar APK no celular", "adb install falhou USER_RESTRICTED", "adb shell input não funciona", "ligar acessibilidade do app", "/aparelho-android-teste". NÃO use para emulador (aceita adb install e input direto), para iOS, nem para aparelho com chip e "Instalar via USB" liberado (adb padrão basta).
---

# aparelho-android-teste

Procedimento para testar app Android num aparelho físico Xiaomi (HyperOS) **sem chip**, onde o adb é parcialmente bloqueado. Fronteira: só vale para aparelho físico Xiaomi/HyperOS; emulador e iOS ficam fora.

**Argumento:** `$ARGUMENTS` — o que fazer (`instalar <apk>`, `acessibilidade <pacote>`, `tela <ação>`, `diagnosticar`). Vazio → pergunte a etapa e o pacote do app.

Convenção: tudo que vem marcado **[medido]** foi observado em HyperOS/Android 14 (Poco X5 Pro, dez/2026), não está em doc oficial e pode variar por versão. O aparelho é sempre o de `$ANDROID_SERIAL` (confira com `adb devices`; nunca escreva o serial em task, PR ou doc).

## Token discipline

- Leia só a seção da etapa pedida. `adb logcat` sempre filtrado (`-d | grep`), nunca o buffer inteiro.
- Captura de tela só quando precisar conferir; reduza a imagem (ver "Toque") antes de ler.

## Safe-mode

- Nunca instale, atualize ou desinstale app sem pedido explícito, e só no aparelho de `$ANDROID_SERIAL`.
- Nunca tente contornar a recusa do chip (root, flags ocultas, alterar `settings` protegidos). A recusa é política do fabricante: o passo humano é o caminho.
- Não ligue proteções do app testado que travem a desinstalação (ver bloco do app).
- Toque do Toque só em telas de teste; nada de compra, login real ou dado de cliente no aparelho.

## Fallback

- `adb devices` sem `$ANDROID_SERIAL` (vazio, `unauthorized`, `offline`): pare e peça cabo/autorização da depuração USB; não chute outro aparelho.
- Toque instalado mas sem resposta ao `ping`: Acessibilidade desligada (ver passo 3); informe e peça o passo humano.
- Etapa humana não confirmada: marque "não verificado" no output, nunca "ok".

## 1. O que o aparelho sem chip recusa

[medido] Sem chip, o HyperOS recusa pelo adb: `adb install` (`INSTALL_FAILED_USER_RESTRICTED`), `adb shell input` (falta `INJECT_EVENTS`), `pm grant` e `settings put secure`. As opções "Instalar via USB" e "Depuração USB (configurações de segurança)" só ficam disponíveis com chip. Referência geral do adb: https://developer.android.com/tools/adb

Consequência: instalar e injetar toque **não** vão pelos caminhos padrão; use os passos 2 a 4.

## 2. Instalar um APK (MediaStore + instalador)

**Pré-requisito:** a instalação pode apagar a lista de Acessibilidade (passo 3). Antes de instalar, registre `adb -s "$ANDROID_SERIAL" shell settings get secure enabled_accessibility_services` e, depois, siga a rotina da seção 3.

```bash
adb -s "$ANDROID_SERIAL" push app.apk /sdcard/Download/ || exit 1   # push falhou: pare, não consulte o MediaStore
adb -s "$ANDROID_SERIAL" shell content call --method scan_volume --uri content://media --arg external_primary
adb -s "$ANDROID_SERIAL" shell content query --uri content://media/external/file --projection _id --where "\"_display_name='app.apk' AND relative_path='Download/'\""
adb -s "$ANDROID_SERIAL" shell am start -a android.intent.action.VIEW -t application/vnd.android.package-archive -d content://media/external/file/<id> --grant-read-uri-permission
```

- Se o `push` falhar, **pare**: uma cópia antiga de `app.apk` em `Download/` ainda daria uma linha no `query` e abriria o build velho. Confira a versão no instalador antes de tocar em Instalar.
- O `scan_volume` registra o arquivo no MediaStore (https://developer.android.com/reference/android/provider/MediaStore); o `<id>` vem do `query`. As aspas duplas escapadas são necessárias: o shell do aparelho remove as simples (sem elas o SQLite lê `app.apk` como coluna). Use o id só se vier **exatamente uma** linha; vazia, repita o scan e confira o nome; mais de uma, apague a cópia velha. Não chute o id.
- O toque em **Instalar/Atualizar é humano**: [medido] o instalador do sistema ignora o Toque. Peça ao usuário e espere confirmação.
- O Play Protect pode abrir um alerta. Para não enviar o app ao Google, o usuário escolhe **Mais detalhes > Instalar sem verificar**. Sobre o Play Protect: https://support.google.com/googleplay/answer/2812853

## 3. Ligar a Acessibilidade de app fora da loja

App instalado fora da loja entra em "configurações restritas": https://support.google.com/android/answer/12623953

1. Libere pelo adb antes: `adb -s "$ANDROID_SERIAL" shell appops set <pacote> ACCESS_RESTRICTED_SETTINGS allow` (confira com `appops get <pacote>`).
2. Ajustes > Acessibilidade > Apps transferidos por download > o app > chave.
3. [medido] O diálogo **"Perigo"** da Xiaomi: marcar a caixa, esperar a contagem de cerca de 10 s até o OK liberar e tocar OK.

O Toque dá conta do passo 3 para **outros** apps; para ligar o **próprio** Toque o toque é humano.

**Instalar ou atualizar um app fora da loja apaga a lista inteira de serviços de Acessibilidade** [medido em HyperOS/Android 14, 15/12 04:37:37]: atualizar só o app testado deixou `enabled_accessibility_services` = `null` e desligou também o Toque, que não foi atualizado. O appops do app atualizado volta para `deny`. Rotina em **cada** instalação:

1. **Antes** de instalar, registre a lista: `adb -s "$ANDROID_SERIAL" shell settings get secure enabled_accessibility_services` (leitura). Depois da instalação, `null` = tudo desligado; restaure a partir do registro.
2. Libere o appops do **Toque** (`appops set br.com.auditore.toque ACCESS_RESTRICTED_SETTINGS allow`, passo 1 acima) e peça ao **humano** que religue o Toque (passos 2 e 3).
3. Com `toque ping` respondendo, o **Toque religa os outros apps** (passos 1 a 3 do app testado) e você confere de novo o `settings get` contra o registro.

Nunca comece o teste antes de o `ping` responder e a lista conter os serviços esperados.

## 4. Controlar a tela com o Toque

App auxiliar "Toque (teste)" (serviço de Acessibilidade): executa toques por gesto (`dispatchGesture`: https://developer.android.com/reference/android/accessibilityservice/AccessibilityService) e lê a tela a partir de comandos do adb. Hoje é um repo local (`~/ws/auditore/toque-android`), ainda sem remote; o script é `scripts/toque`: nos exemplos, `toque` = `alias toque=~/ws/auditore/toque-android/scripts/toque` (ou o caminho completo). Usa `$ANDROID_HOME/platform-tools/adb` e `-s "$ANDROID_SERIAL"` quando definido. Imprime só o JSON `{"ok":...,"cmd":...,"detail":...}`; sai 0 se `ok:true`, 1 se `ok:false`, 2 se não há aparelho ou serviço.

| Comando | O que faz |
|---|---|
| `toque ping` | versão do app e estado do serviço |
| `toque tap X Y` / `toque longpress X Y` | toque curto / longo |
| `toque swipe X1 Y1 X2 Y2 [MS]` | deslize |
| `toque taptext TEXTO [INDEX] [true\|false] [--click]` | toca no nó com o texto; 3º arg = `exact` (padrão `false`) |
| `toque tapid PACOTE:id/NOME [INDEX] [--click]` | idem, por id de recurso |
| `toque taprow TEXTO [right\|left] [INSET] [INDEX]` | toca na ponta da linha do texto (x = largura − INSET, padrão 147); para chaves que a árvore não expõe |
| `toque type TEXTO` | substitui o texto do campo com foco |
| `toque global back\|home\|recents\|notifications\|quicksettings\|lock\|screenshot` | ação global |
| `toque scroll up\|down\|left\|right` | rola o primeiro nó rolável |
| `toque dump [--full]` | resumo em texto da árvore; `--full` também devolve o resumo no `resultData` (vai para o logcat) |
| `toque dumpfile [DESTINO]` | baixa o `dump.json` completo (padrão `./dump.json`) |
| `toque shot ARQ.png` | captura de tela |

Padrão de `taptext`/`tapid` = gesto no centro dos bounds; `--click` usa `ACTION_CLICK` de acessibilidade. O `dump` pode conter o que está na tela: apague quando terminar.

Fluxo típico (abrir, tocar, conferir):

```bash
export ANDROID_SERIAL=...            # aparelho de teste
toque ping                           # serviço ativo?
toque taptext 'Continuar'            # gesto no botão
toque shot /tmp/tela.png             # conferir a tela nova
toque taprow 'Nome da opção'         # ligar chave dos Ajustes sem árvore
```

- **Flutter** [medido]: `ACTION_CLICK` não dispara o botão (responde `ok:true` e a tela não muda), por isso o padrão é o gesto; use `--click` só em UI nativa. O `dump` às vezes devolve a árvore da tela anterior. **Toque por gesto e confira por `toque shot`.**
- [medido] Chaves dos Ajustes da Xiaomi não aparecem na árvore: use `taprow` ou a coordenada da captura. Com a captura reduzida a 800 px de altura, o fator é 3 (coordenada real = imagem × 3).
- `exit 2`: rode antes `adb devices`. Sem `$ANDROID_SERIAL` em `device` = cabo/autorização (Fallback); aparelho ok e sem resposta = Acessibilidade do Toque inativa → passo 3.
- [medido] O Toque às vezes responde `concluido` sem o toque chegar ao aparelho. `toque global home` destrava; **confira a tela (`toque shot`) depois de cada toque**.

## 5. Abrir uma tela dos Ajustes limpa

```bash
adb -s "$ANDROID_SERIAL" shell am start -a <ação> -f 0x10008000
```

`0x10008000` = `FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_CLEAR_TASK` (https://developer.android.com/reference/android/content/Intent). [medido] Sem ela, o Ajustes volta uma página velha da tarefa anterior.

## 6. Humano ou Toque? (logcat)

O usuário pode mexer no aparelho durante o teste. [medido] No logcat, tag `MIUIInput`: toques com `deviceId=4` são humanos; os do Toque saem com `deviceId=-1`.

```bash
adb -s "$ANDROID_SERIAL" logcat -d | grep MIUIInput | grep -E 'deviceId=(4|-1)([^0-9]|$)' | tail -20
```

Se o `deviceId` humano for outro em outra versão, descubra pelo toque de teste do usuário e registre.

## 7. Gravar a tela

```bash
scrcpy -s "$ANDROID_SERIAL" --no-window --no-playback --no-control --no-audio --record x.mp4 &
REC_PID=$!    # guarde já; outro job em segundo plano mudaria o $!
# ao terminar: kill -TERM "$REC_PID"
```

[medido] Encerre com **SIGTERM**: SIGINT em segundo plano deixa o MP4 sem índice (não abre). Sobre o scrcpy: https://github.com/Genymobile/scrcpy

## Stopou (específico do app)

- Lockdown da VPN: `adb shell settings get secure always_on_vpn_lockdown` (leitura funciona); regras: `adb shell ip rule | grep -c prohibit`; internet: `adb shell ping -c1 -w3 8.8.8.8` — [medido] com lockdown o ping do shell **falha**, é esperado, não é queda.
- Teste sempre com **tempo de espera 0** (definido pelo owner do produto).
- **Não ligar "Desinstalação do app"**: a proteção só libera a desinstalação no fim do plano e prende o aparelho de teste.

## Output

```
Aparelho: $ANDROID_SERIAL (conectado: sim/não)
Etapa: <instalar|acessibilidade|tela|diagnóstico>
Feito: <1 linha>   Passo humano pendente: <nenhum|qual>
Não verificado: <o que ficou sem conferir>
```
