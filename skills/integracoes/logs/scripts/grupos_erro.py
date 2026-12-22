"""Resume em uma linha por grupo a resposta do groupStats (Error Reporting) lida da entrada padrão.

Fica fora do gcp.sh porque ali o Python ia entre aspas do shell, e a aspa escapada dentro da f-string
dava SyntaxError. O commit b777536 consertou uma linha e deixou outra; em arquivo próprio não há o que escapar.
"""
import json
import sys

d = json.load(sys.stdin)
if "error" in d:
    e = d["error"]
    print("  NÃO VERIFICADO — %s: %s" % (e.get("code"), str(e.get("message"))[:160]))
    sys.exit(0)
groups = d.get("errorGroupStats", [])
if not groups:
    print("  nenhum grupo de erro no período")
for g in groups:
    msg = (g.get("representative", {}).get("message") or "").split("\n")[0][:150]
    svcs = ",".join(sorted({s.get("service", "?") for s in g.get("affectedServices", [])}))
    first, last = g.get("firstSeenTime", "")[:16], g.get("lastSeenTime", "")[:16]
    print("  %6sx  %s → %s  [%s]  %s" % (g.get("count", "?"), first, last, svcs, msg))
