#!/usr/bin/env python3
# invariant: hits are Pass F candidates, never findings; always exit 0 so a detector cannot block the review.
import re
import sys

MARKERS = [
    ("suppression", re.compile(r"eslint-disable")),
    ("suppression", re.compile(r"@ts-(ignore|expect-error|nocheck)")),
    ("suppression", re.compile(r"#\s*noqa")),
    ("suppression", re.compile(r"#\s*type:\s*ignore")),
    ("suppression", re.compile(r"pylint:\s*disable")),
    ("suppression", re.compile(r"rubocop:\s*disable")),
    ("suppression", re.compile(r"@SuppressWarnings")),
    ("suppression", re.compile(r"//\s*nolint|\bnolint:")),
    ("suppression", re.compile(r"biome-ignore")),
    ("suppression", re.compile(r"#pragma\s+warning\s*\(?\s*disable", re.I)),
    ("test-dodge", re.compile(r"\.(only|skip)\s*\(")),
    ("test-dodge", re.compile(r"\b(xit|xdescribe|xtest)\s*\(")),
    ("test-dodge", re.compile(r"@pytest\.mark\.skip|@unittest\.skip")),
    ("test-dodge", re.compile(r"\bt\.Skip\s*\(")),
    ("hook-bypass", re.compile(r"--no-verify\b")),
    ("tls-bypass", re.compile(r"rejectUnauthorized\s*:\s*false|verify\s*=\s*False|InsecureSkipVerify|NODE_TLS_REJECT_UNAUTHORIZED")),
    ("type-bypass", re.compile(r"\bas\s+any\b|\bas\s+unknown\s+as\b")),
    ("error-swallow", re.compile(r"except(\s+\w+)?\s*:\s*pass\b|catch\s*(\([^)]*\))?\s*\{\s*\}")),
    ("unsafe-html", re.compile(r"dangerouslySetInnerHTML|bypassSecurityTrust")),
    ("sync-hack", re.compile(r"\btime\.sleep\s*\(|\bThread\.sleep\s*\(")),
]

HUNK_RE = re.compile(r"^@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")

# Quem edita estes arquivos comanda o agente, o editor ou o CI de quem abre o repo. Vale em qualquer
# pasta, exceto .github/, que o GitHub só lê na raiz. Sem distinção de maiúsculas: no macOS e no
# Windows, claude.md abre como CLAUDE.md.
AGENT_CONFIG = re.compile(
    r"(^|/)(CLAUDE\.md|AGENTS\.md|GEMINI\.md|\.cursorrules|\.mcp\.json|\.vscode/(tasks|settings|launch)\.json)$"
    r"|(^|/)\.(claude|codex|grok|cursor|devcontainer|husky|githooks)/"
    r"|^\.github/(workflows/|copilot-instructions\.md$)",
    re.I,
)

C_ESCAPES = {b"n": b"\n", b"t": b"\t", b"r": b"\r", b"a": b"\a", b"b": b"\b", b"f": b"\f", b"v": b"\v"}


def unquote(name: str) -> str:
    """Nome de arquivo como o git o imprime: com acento ou aspas, vem entre aspas e em octal."""
    name = name.split("\t")[0]  # tab depois do nome é do formato do diff; dentro dele viria escapado
    if len(name) < 2 or not (name.startswith('"') and name.endswith('"')):
        return name
    raw = re.sub(
        rb"\\([0-7]{3}|.)",
        lambda m: bytes([int(m[1], 8) & 255]) if len(m[1]) == 3 else C_ESCAPES.get(m[1], m[1]),
        name[1:-1].encode("utf-8", "replace"),
    )
    return raw.decode("utf-8", "replace")


def strip_side(name: str) -> str:
    """Tira o a/ ou b/ (ou i/, w/, c/, o/ de diff.mnemonicPrefix); com diff.noprefix não há o que tirar."""
    return re.sub(r"^[abciow]/", "", name)


class FileDiff:
    """O que o cabeçalho do diff diz de um arquivo. old ou new None: não existe naquele lado."""

    def __init__(self, header: str = "") -> None:
        # Arquivo vazio, binário ou só com troca de modo não traz ---/+++: sobra "a/X b/X", com X igual.
        half = strip_side(unquote(header[: (len(header) - 1) // 2])) or None
        self.old = self.new = half
        self.status = "alterado"
        self.line = 1
        self.touched = False

    def read_header(self, line: str) -> None:
        if line.startswith("new file"):
            self.status = "criado"
        elif line.startswith("deleted file"):
            self.status = "apagado"
        elif line.startswith("rename from "):
            self.old, self.status = unquote(line[12:]), "renomeado"
        elif line.startswith("rename to "):
            self.new = unquote(line[10:])
        elif line.startswith("copy to "):
            self.old, self.new, self.status = None, unquote(line[8:]), "criado"
        elif line.startswith("--- "):
            name = unquote(line[4:])
            self.old = None if name == "/dev/null" else strip_side(name)
        elif line.startswith("+++ "):
            name = unquote(line[4:])
            self.new = None if name == "/dev/null" else strip_side(name)

    def touch(self, line: int) -> None:
        if not self.touched:
            self.touched, self.line = True, max(line, 1)

    def agent_config(self) -> "str | None":
        if not any(p and AGENT_CONFIG.search(p) for p in (self.old, self.new)):
            return None
        note = f"renomeado de {self.old}" if self.status == "renomeado" else self.status
        return f"{self.new or self.old}:{self.line}\tagent-config\t{note}"


def main() -> int:
    # Diff traz byte de qualquer encoding e \r solto no meio da linha; nenhum dos dois pode derrubar a
    # leitura nem desalinhar a contagem do hunk.
    sys.stdin.reconfigure(errors="replace", newline="\n")
    sys.stdout.reconfigure(errors="replace")
    current = None
    new_line = 0
    old_left = new_left = 0
    hits = 0

    def close(file: "FileDiff | None") -> int:
        found = file.agent_config() if file else None
        if found:
            print(found)
        return 1 if found else 0

    for raw in sys.stdin:
        line = raw.rstrip("\r\n")
        # Fora do hunk é cabeçalho. A contagem do @@ decide, não o prefixo: uma linha de conteúdo
        # "++ b/x" sai no diff como "+++ b/x" e se passaria por outro arquivo.
        if old_left <= 0 and new_left <= 0:
            m = HUNK_RE.match(line)
            if m and current:
                old_left, new_left = int(m[1] or 1), int(m[3] or 1)
                new_line = int(m[2])
            elif line.startswith("diff --git "):
                hits += close(current)
                current = FileDiff(line[11:])
            elif line.startswith("--- ") and (current is None or current.touched):
                hits += close(current)  # diff sem a linha "diff --git"
                current = FileDiff()
                current.read_header(line)
            elif current:
                current.read_header(line)
            continue
        if line.startswith("+"):
            current.touch(new_line)
            content = line[1:]
            for category, rx in MARKERS:
                if rx.search(content):
                    print(f"{current.new}:{new_line}\t{category}\t{content.strip()[:160]}")
                    hits += 1
                    break
            new_line += 1
            new_left -= 1
        elif line.startswith("-"):
            current.touch(new_line)
            old_left -= 1
        elif not line.startswith("\\"):
            new_line += 1
            old_left -= 1
            new_left -= 1
    hits += close(current)
    print(f"scan: {hits} candidate(s)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
