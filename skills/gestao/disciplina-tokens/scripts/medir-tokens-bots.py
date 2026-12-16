#!/usr/bin/python3 -I
"""Mede tokens dos bots nos históricos locais. Não chama modelo.

Precheck de automação: exit 0 acorda (algum bot passou do teto); exit 1 pula
(ninguém passou); exit 2 pula por configuração errada. Rode com --print para
ver o motivo. `automations run` não executa o precheck.

Argumento prevalece sobre a variável.

  --projetos DIR   TOKENS_PROJETOS   pasta dos históricos (padrão ~/.claude/projects)
  --prefixo TEXTO  TOKENS_PREFIXO    início do nome das pastas dos bots (obrigatório)
  --estado DIR     TOKENS_ESTADO     relatório (padrão ~/.orca/state)
  --dias N         TOKENS_DIAS       janela em dias (padrão 7)
  --print                           imprime o relatório

Tetos, só por variável: TETO_CTX_MEDIANO (padrão 200000, mediana de contexto)
e TETO_RELEITURA (padrão 500000000, tokens relidos na janela).

O nome da pasta codifica o caminho do projeto. --prefixo é o trecho comum a
essas pastas, texto literal, sem barra e sem curinga.

A janela vale para o timestamp de cada evento. O mtime do arquivo só pula
arquivo que não foi escrito na janela. Sem timestamp, o evento não entra.

Cada prefixo grava em TOKENS_ESTADO/por-prefixo/<slug>/. A linha pasta= do
relatório é esse diretório. Alerta (exit 0) cria alerta-<carimbo>.txt novo e
não apaga os anteriores. Medição sem alerta não cria nem apaga alerta-*.txt.
O log acumulado, tokens-bots.log, não é o relatório que o bot lê.
"""
import argparse
import collections
import datetime
import glob
import hashlib
import json
import os
import sys
import time

CAMPOS = (
    "input_tokens",
    "cache_read_input_tokens",
    "cache_creation_input_tokens",
    "output_tokens",
)
ENTRADA = CAMPOS[:3]


def morrer(msg):
    print("medir-tokens-bots: %s" % msg, file=sys.stderr)
    sys.exit(2)


def inteiro(nome, texto, minimo):
    try:
        n = int(texto)
    except (TypeError, ValueError):
        morrer("%s precisa ser inteiro, recebeu %r" % (nome, texto))
    if n < minimo:
        morrer("%s precisa ser >= %d" % (nome, minimo))
    return n


def args():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--projetos", default=os.environ.get("TOKENS_PROJETOS") or os.path.expanduser("~/.claude/projects"))
    p.add_argument("--prefixo", default=os.environ.get("TOKENS_PREFIXO") or "")
    p.add_argument("--estado", default=os.environ.get("TOKENS_ESTADO") or os.path.expanduser("~/.orca/state"))
    p.add_argument("--dias", default=os.environ.get("TOKENS_DIAS") or "7")
    p.add_argument("--print", dest="mostrar", action="store_true")
    ns = p.parse_args()
    ns.dias = inteiro("dias", ns.dias, 1)
    ns.teto_ctx = inteiro("TETO_CTX_MEDIANO", os.environ.get("TETO_CTX_MEDIANO") or "200000", 1)
    ns.teto_rel = inteiro("TETO_RELEITURA", os.environ.get("TETO_RELEITURA") or "500000000", 1)
    if not ns.prefixo.strip():
        morrer("falta --prefixo ou TOKENS_PREFIXO")
    if any(c in ns.prefixo for c in "/*?[]\\"):
        morrer("prefixo é texto literal, sem barra nem curinga")
    return ns


def na_janela(obj, corte):
    ts = obj.get("timestamp") if isinstance(obj, dict) else None
    if not isinstance(ts, str):
        return False
    try:
        quando = datetime.datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return False
    return quando >= corte


def slug_prefixo(prefixo):
    limpo = "".join(c if c.isalnum() or c in "._-" else "-" for c in prefixo)
    limpo = limpo.strip("-")[:40] or "prefixo"
    digest = hashlib.sha256(prefixo.encode("utf-8")).hexdigest()[:8]
    return "%s-%s" % (limpo, digest)


def medir_pasta(pasta, corte):
    sessoes, chamadas, ctxs = 0, 0, []
    tot = collections.Counter()
    modelos = collections.Counter()
    for arq in glob.glob(os.path.join(pasta, "*.jsonl")):
        # Arquivo quieto desde antes da janela não tem evento novo: escrever
        # um evento atualiza o mtime. O filtro de verdade é o timestamp.
        if os.path.getmtime(arq) < corte:
            continue
        neste = 0
        with open(arq, errors="ignore") as fh:
            for linha in fh:
                if '"usage"' not in linha:
                    continue
                try:
                    obj = json.loads(linha)
                except ValueError:
                    continue
                if not na_janela(obj, corte):
                    continue
                msg = obj.get("message", {})
                uso = msg.get("usage") if isinstance(msg, dict) else None
                if not uso:
                    continue
                neste += 1
                for k in CAMPOS:
                    tot[k] += uso.get(k, 0) or 0
                ctxs.append(sum((uso.get(k, 0) or 0) for k in ENTRADA))
                modelos[msg.get("model") or "?"] += uso.get("cache_read_input_tokens", 0) or 0
        if neste:
            sessoes += 1
            chamadas += neste
    return sessoes, chamadas, ctxs, tot, modelos


def main():
    op = args()
    projetos = os.path.expanduser(op.projetos)
    if not os.path.isdir(projetos):
        morrer("pasta de projetos não existe: %s" % projetos)
    pastas = sorted(d for d in glob.glob(os.path.join(projetos, op.prefixo + "*")) if os.path.isdir(d))
    if not pastas:
        morrer("nenhuma pasta com o prefixo %r em %s" % (op.prefixo, projetos))

    corte = time.time() - op.dias * 86400
    linhas, alertas = [], []
    for pasta in pastas:
        nome = os.path.basename(pasta)
        bot = nome[len(op.prefixo):] if nome.startswith(op.prefixo) else nome
        bot = bot or nome
        _sessoes, chamadas, ctxs, tot, modelos = medir_pasta(pasta, corte)
        if not chamadas:
            continue
        ctxs.sort()
        # Índice n//2, igual à medição de origem, para a série semanal continuar comparável.
        mediana = ctxs[len(ctxs) // 2]
        releitura = tot["cache_read_input_tokens"]
        peso = sum(modelos.values()) or 1
        mods = ", ".join("%s %d%%" % (k, v * 100 // peso) for k, v in modelos.most_common(2))
        linhas.append(
            "%s: %d chats, %d chamadas, releitura %.0fM, contexto típico %dk (máx %dk), saída %.1fM, modelos: %s"
            % (bot, _sessoes, chamadas, releitura / 1e6, mediana // 1000, ctxs[-1] // 1000, tot["output_tokens"] / 1e6, mods)
        )
        motivos = []
        if mediana > op.teto_ctx:
            motivos.append("contexto típico acima de %dk" % (op.teto_ctx // 1000))
        if releitura > op.teto_rel:
            motivos.append("releitura acima de %dM" % (op.teto_rel // 1000000))
        if motivos:
            alertas.append("%s (%s)" % (bot, "; ".join(motivos)))

    estado = os.path.expanduser(op.estado)
    pasta_prefixo = os.path.join(estado, "por-prefixo", slug_prefixo(op.prefixo))
    carimbo = "%s-%d" % (time.strftime("%Y%m%d-%H%M%S"), os.getpid())
    alerta = ""
    if alertas:
        alerta = os.path.join(pasta_prefixo, "alerta-%s.txt" % carimbo)
    texto = "Medição de %s, últimos %d dias.\n" % (time.strftime("%Y-%m-%d %H:%M"), op.dias)
    texto += "pasta=%s\n" % pasta_prefixo
    texto += "alerta=%s\n" % (alerta or "nenhum")
    texto += "Acima do teto: " + (", ".join(alertas) if alertas else "nenhum") + "\n\n"
    texto += ("\n".join(linhas) if linhas else "Nenhum chat na janela.") + "\n"

    try:
        os.makedirs(pasta_prefixo, exist_ok=True)
        if alerta:
            with open(alerta, "w") as fh:
                fh.write(texto)
        with open(os.path.join(estado, "tokens-bots.log"), "a") as fh:
            nomes = ",".join(a.split(" ", 1)[0] for a in alertas) or "-"
            fh.write("%s acima=%s\n" % (time.strftime("%Y-%m-%d %H:%M"), nomes))
    except OSError as exc:
        morrer("não gravou o relatório em %s (%s)" % (estado, exc.strerror))

    if op.mostrar:
        print(texto, end="")
    sys.exit(0 if alertas else 1)


if __name__ == "__main__":
    main()
