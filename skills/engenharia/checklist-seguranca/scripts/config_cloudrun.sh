#!/usr/bin/env bash
# Configuração de segurança de um serviço Cloud Run, só leitura e sem valores de segredo.
# Uso: config_cloudrun.sh <servico> <projeto> <regiao> [ENV_DE_MODO ...]
# Imprime: tráfego e tags (tag em revisão com 0% = código antigo exposto), imagem servida,
# ingress, nomes de env vindos do cofre, nomes de env literais com cara de segredo e o valor
# apenas das envs de modo passadas como argumento (flags, nunca segredo).
set -euo pipefail
svc="${1:?servico}"; proj="${2:?projeto}"; reg="${3:?regiao}"; shift 3
json="$(gcloud run services describe "$svc" --project "$proj" --region "$reg" --format=json)"
SVC_JSON="$json" MODE_KEYS="$*" python3 -I - <<'PY'
import json, os, re
d = json.loads(os.environ["SVC_JSON"])
modes = set(os.environ.get("MODE_KEYS", "").split())
print("tráfego e tags:")
servindo = {t.get("revisionName") for t in d["status"].get("traffic", []) if t.get("percent", 0)}
for t in d["status"].get("traffic", []):
    pct = t.get("percent", 0)
    tag = t.get("tag", "")
    flag = "  <- tag em revisão sem tráfego (serve código antigo; rollback documentado é exceção)" if tag and t.get("revisionName") not in servindo else ""
    print("  %s %s%% %s%s" % (t.get("revisionName"), pct, tag, flag))
c = d["spec"]["template"]["spec"]["containers"][0]
print("imagem:", c["image"])
print("ingress:", d["metadata"].get("annotations", {}).get("run.googleapis.com/ingress"))
env = c.get("env", [])
cofre = sorted(e["name"] for e in env if "valueFrom" in e)
suspeita = re.compile(r"SECRET|PASSWORD|PASS$|TOKEN|PRIVATE|API_KEY|APIKEY|_KEY$|DATABASE_URL|MONGO.*URL|CREDENTIAL")
nao_segredo = re.compile(r"(_ENABLED|_MODE|_MIN|_VERSION|_ROLE_ID|_SITE_KEY|EXPIRE)")
lit = sorted(e["name"] for e in env if "value" in e and suspeita.search(e["name"]) and not nao_segredo.search(e["name"]))
print("env do cofre (%d): %s" % (len(cofre), " ".join(cofre) or "-"))
print("env literal com nome de segredo (%d): %s" % (len(lit), " ".join(lit) or "-"))
for e in env:
    if e["name"] in modes:
        if "value" in e and not suspeita.search(e["name"]):
            print("modo %s=%s" % (e["name"], e["value"][:40]))
        else:
            print("modo %s: não impresso (parece segredo ou vem do cofre)" % e["name"])
for m in sorted(modes - {e["name"] for e in env}):
    print("modo %s: ausente (vale o default do código)" % m)
PY
