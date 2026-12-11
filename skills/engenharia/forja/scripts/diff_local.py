#!/usr/bin/env python3
"""Diff local da forja: tudo o que mudou contra a base (commitado, staged, unstaged e untracked).
Uso: diff_local.py [--base REF]          procura segredos nas linhas novas; exit 1 se achar (nunca imprime o valor)
     diff_local.py [--base REF] --diff   imprime o diff unificado, para o scan_bypasses.py do julgar-pr
Arquivo proibido (.env*, chaves, credentials.json) no diff: reprova (exit 1) sem ler o conteúdo.
Falha de base ou argumento: exit 2."""
import argparse, re, subprocess, sys

SKIP = re.compile(r"(^|/)(\.env(\.(?!example$)[^/]*)?|credentials\.json|service-account\.json|[^/]*\.(pem|key|p12|pfx))$")
SECRETS = [
    ("chave privada", r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ("AWS access key", r"\bAKIA[0-9A-Z]{16}\b"),
    ("token GitHub", r"\bgh[pousr]_[A-Za-z0-9]{36,}\b"),
    ("token Slack", r"\bxox[baprs]-[A-Za-z0-9-]{10,}"),
    ("chave Google", r"\bAIza[0-9A-Za-z_-]{35}\b"),
    ("credencial em URL", r"://[^/\s:@]+:[^/\s:@]+@"),
    ("atribuição suspeita", r"(?i)(secret|passw(or)?d|token|api[_-]?key)\w*\s*[:=]\s*['\"][^'\"\s]{8,}['\"]"),
]

def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, errors="replace").stdout

def base_ref(arg):
    ref = arg or git("symbolic-ref", "--short", "refs/remotes/origin/HEAD").strip()
    for c in [arg] if arg else filter(None, [ref, "origin/main", "origin/master", "main", "master"]):
        mb = git("merge-base", c, "HEAD").strip()
        if mb:
            return mb
    sys.exit(f"base não resolvida{' (' + arg + ')' if arg else ''}: passe --base REF válida")

def diff(mb):
    out = [l for l in git("diff", mb).splitlines(keepends=True)]
    # git diff não exclui .env tracked do arquivo: remove o bloco inteiro de arquivo pulado
    keep, skipping = [], False
    for l in out:
        if l.startswith("diff --git"):
            skipping = bool(SKIP.search(l.split(" b/", 1)[-1].strip()))
        if not skipping:
            keep.append(l)
    for f in git("ls-files", "--others", "--exclude-standard").splitlines():
        if SKIP.search(f):
            continue
        try:
            lines = open(f, encoding="utf-8").read().splitlines()
        except (UnicodeDecodeError, OSError):
            continue
        keep.append(f"diff --git a/{f} b/{f}\n--- /dev/null\n+++ b/{f}\n@@ -0,0 +1,{len(lines)} @@\n")
        keep += [f"+{l}\n" for l in lines]
    return "".join(keep)

def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--base")
    ap.add_argument("--diff", action="store_true")
    a = ap.parse_args(argv)
    mb = base_ref(a.base)
    proibidos = [f for f in git("diff", "--name-only", mb).splitlines() if SKIP.search(f)]
    for f in proibidos:
        print(f"{f}\tarquivo proibido no diff (conteúdo não lido)", file=sys.stderr if a.diff else sys.stdout)
    text = diff(mb)
    if a.diff:
        sys.stdout.write(text)
        return 1 if proibidos else 0
    path, n, hits = None, 0, len(proibidos)
    for l in text.splitlines():
        if l.startswith("+++ b/"):
            path = l[6:]
        elif l.startswith("@@"):
            n = int(re.search(r"\+(\d+)", l).group(1)) - 1
        elif l.startswith("+") and not l.startswith("+++"):
            n += 1
            for nome, rx in SECRETS:
                if re.search(rx, l[1:]):
                    print(f"{path}:{n}\t{nome}")
                    hits += 1
                    break
        elif not l.startswith(("-", "\\", "diff", "---", "index")):
            n += 1
    print(f"segredos: {hits} achado(s)", file=sys.stderr)
    return 1 if hits else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
