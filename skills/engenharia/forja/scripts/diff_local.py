#!/usr/bin/env python3
"""Diff local da forja: tudo o que mudou contra a base (commitado, staged, unstaged e untracked).
Uso: diff_local.py [--base REF]          procura segredos nas linhas novas; exit 1 se achar (nunca imprime o valor)
     diff_local.py [--base REF] --diff   imprime o diff unificado, para o scan_bypasses.py do julgar-pr
Arquivo proibido (.env*, chaves, credentials.json) no diff: reprova (exit 1) sem ler o conteúdo.
Falha de base ou argumento: exit 2."""
import argparse, os, re, subprocess, sys

SKIP = re.compile(r"(^|/)(\.env(\.(?!example$)[^/]*)?|credentials\.json|service-account\.json|[^/]*\.(pem|key|p12|pfx))$")
SECRETS = [
    ("chave privada", r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ("AWS access key", r"\bAKIA[0-9A-Z]{16}\b"),
    ("token GitHub", r"\bgh[pousr]_[A-Za-z0-9]{36,}\b"),
    ("token Slack", r"\bxox[baprs]-[A-Za-z0-9-]{10,}"),
    ("chave Google", r"\bAIza[0-9A-Za-z_-]{35}\b"),
    ("credencial em URL", r"://[^/\s:@]+:[^/\s:@]+@"),
]
# atribuição suspeita: acha a atribuição uma vez e só então classifica o nome (sem \w* repetido por ocorrência)
ATRIB = re.compile(r"(?<![\w-])([\w-]+)\s*[:=]\s*['\"][^'\"\s]{8,}['\"]")
NOME_SUSPEITO = re.compile(r"(?i)secret|passw(or)?d|token|api[_-]?key")

def achado(linha):
    for nome, rx in SECRETS:
        if re.search(rx, linha):
            return nome
    for m in ATRIB.finditer(linha):
        if NOME_SUSPEITO.search(m.group(1)):
            return "atribuição suspeita"
    return None

class Falha(Exception):
    pass

def env_limpo():
    # GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE etc. herdados fariam o git olhar outro repositório
    return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}

def git(*a, raiz=None, tolerar=False):
    """Roda o git na raiz, sem driver externo de diff. Falha obrigatória -> Falha (exit 2)."""
    r = subprocess.run(["git", "-c", "core.quotepath=false", "--literal-pathspecs", *a], cwd=raiz,
                       capture_output=True, env=env_limpo())
    if r.returncode != 0 and not tolerar:
        msg = r.stderr.decode("utf-8", "replace").strip().splitlines()
        raise Falha(f"git {a[0]} falhou (exit {r.returncode}): {msg[0] if msg else 'sem mensagem'}")
    return r.stdout.decode("utf-8", "replace") if r.returncode == 0 else ""

def base_ref(arg, raiz):
    if arg:
        candidatos = [arg]
    else:
        ref = git("symbolic-ref", "--short", "refs/remotes/origin/HEAD", raiz=raiz, tolerar=True).strip()
        candidatos = list(filter(None, [ref, "origin/main", "origin/master", "main", "master"]))
    for c in candidatos:
        mb = git("merge-base", c, "HEAD", raiz=raiz, tolerar=True).strip()  # base ausente é esperado
        if mb:
            return mb
    raise Falha(f"base não resolvida{' (' + arg + ')' if arg else ''}: passe --base REF válida")

def nomes(args, raiz):
    return [n for n in git(*args, "-z", raiz=raiz).split("\0") if n]

def bloco_novo(raiz, f):
    """Diff de arquivo não rastreado sem seguir symlink (como o git: o conteúdo é o alvo textual)."""
    p = os.path.join(raiz, f)
    try:
        if os.path.islink(p):
            linhas, modo = [os.readlink(p)], "120000"
        elif os.path.isfile(p):
            with open(p, "rb") as fh:
                dados = fh.read()
            if b"\0" in dados[:8000]:  # binário (critério do git): sem linhas de texto para varrer
                return f"diff --git a/{f} b/{f}\nnew file mode 100644\nBinary files /dev/null and b/{f} differ\n"
            # política: decodifica com substituição, para nunca descartar um arquivo; só LF separa linhas
            linhas, modo = dados.decode("utf-8", "replace").split("\n"), "100644"
            if linhas and linhas[-1] == "":
                linhas.pop()
        else:
            return None
    except OSError as e:
        raise Falha(f"não consegui ler {f}: {e.strerror}")
    return (f"diff --git a/{f} b/{f}\nnew file mode {modo}\n--- /dev/null\n+++ b/{f}\n"
            f"@@ -0,0 +1,{len(linhas)} @@\n" + "".join(f"+{l}\n" for l in linhas))

def coletar(mb, raiz):
    """Retorna (proibidos, [(caminho, patch)]). Sem renames: o caminho de origem também é filtrado."""
    tracked = nomes(["diff", "--name-only", "--no-renames", mb], raiz)
    proibidos = [f for f in tracked if SKIP.search(f)]
    blocos = []
    for f in tracked:
        if f in proibidos:
            continue
        blocos.append((f, git("diff", "--no-ext-diff", "--no-textconv", "--no-renames", "--no-color", mb, "--", f, raiz=raiz)))
    for f in nomes(["ls-files", "--others", "--exclude-standard"], raiz):
        if SKIP.search(f):
            proibidos.append(f)  # não rastreado também reprova, sem ler o conteúdo
            continue
        b = bloco_novo(raiz, f)
        if b:
            blocos.append((f, b))
    return proibidos, blocos

def varrer(path, patch):
    """Achados (linha, rótulo) nas linhas adicionadas; o estado do hunk separa cabeçalho de conteúdo."""
    achados, velho, novo, n = [], 0, 0, 0
    for l in patch.split("\n"):  # só LF: \f e afins dentro da linha não a quebram
        if velho <= 0 and novo <= 0:
            m = re.match(r"@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", l)
            if m:
                velho = int(m.group(1) or 1) if m.group(1) != "0" else 0
                novo = int(m.group(3) or 1) if m.group(3) != "0" else 0
                n = int(m.group(2)) - 1
            continue
        if l.startswith("\\"):
            continue
        if l.startswith("+"):
            n += 1
            novo -= 1
            nome = achado(l[1:])
            if nome:
                achados.append((n, nome))
        elif l.startswith("-"):
            velho -= 1
        else:
            n += 1
            velho -= 1
            novo -= 1
    return achados

def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--base")
    ap.add_argument("--diff", action="store_true")
    a = ap.parse_args(argv)
    # o texto foi decodificado com substituição: a saída tem de aceitar qualquer caractere (PYTHONIOENCODING=ascii)
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    try:
        raiz = git("rev-parse", "--show-toplevel").strip()
        mb = base_ref(a.base, raiz)
        proibidos, blocos = coletar(mb, raiz)
    except Falha as e:
        print(f"diff_local: {e}", file=sys.stderr)
        return 2
    for f in proibidos:
        print(f"{f}\tarquivo proibido no diff (conteúdo não lido)", file=sys.stderr if a.diff else sys.stdout)
    if a.diff:
        sys.stdout.write("".join(p for _, p in blocos))
        return 1 if proibidos else 0
    hits = len(proibidos)
    for path, patch in blocos:
        for n, nome in varrer(path, patch):
            print(f"{path}:{n}\t{nome}")
            hits += 1
    print(f"segredos: {hits} achado(s)", file=sys.stderr)
    return 1 if hits else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
