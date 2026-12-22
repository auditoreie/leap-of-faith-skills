#!/usr/bin/env python3
"""Testes do scan_bypasses.py. Rodar nesta pasta: python3 -B -m unittest test_scan_bypasses

O diff vem do próprio git, num repo temporário: diff escrito à mão erraria justo no que importa aqui,
que é como o git imprime arquivo apagado, renomeado, vazio ou com acento.
"""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("scan_bypasses.py")
# Sem a config de quem roda (diff.noprefix, core.quotepath, hooks) nem GIT_DIR herdado de um hook.
ENV = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
ENV.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")


def git(repo, *args):
    cmd = ["git", "-c", "user.name=t", "-c", "user.email=t@exemplo.test", *args]
    return subprocess.run(cmd, cwd=repo, env=ENV, check=True, capture_output=True).stdout


def git_diff(before, after, *config):
    """Diff entre dois estados, cada um {caminho: conteúdo}; config é "-c", "chave=valor"."""
    with tempfile.TemporaryDirectory() as repo:
        git(repo, "init", "-q")
        for files in (before, after):
            git(repo, "rm", "-rfq", "--ignore-unmatch", ".")
            for path, content in files.items():
                target = Path(repo, path)
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(content.encode())
            git(repo, "add", "-Af")
            git(repo, "commit", "-qm", "x", "--allow-empty")
        return git(repo, *config, "diff", "-M", "HEAD~1", "HEAD")


def scan(diff):
    done = subprocess.run([sys.executable, str(SCRIPT)], input=diff, capture_output=True)
    lines = done.stdout.decode().splitlines()
    return done.returncode, [tuple(line.split("\t")) for line in lines], done.stderr.decode().strip()


class ScanTest(unittest.TestCase):
    def assert_scan(self, diff, expected):
        code, hits, summary = scan(diff)
        self.assertEqual(hits, expected)
        self.assertEqual(summary, f"scan: {len(expected)} candidate(s)")
        self.assertEqual(code, 0)


class AgentConfigTest(ScanTest):
    def test_criado(self):
        self.assert_scan(git_diff({}, {"CLAUDE.md": "regra\n"}), [("CLAUDE.md:1", "agent-config", "criado")])

    def test_criado_vazio(self):
        self.assert_scan(git_diff({}, {".husky/pre-push": ""}), [(".husky/pre-push:1", "agent-config", "criado")])

    def test_alterado_aponta_a_primeira_linha_mudada(self):
        body = "".join(f"linha {n}\n" for n in range(1, 10))
        diff = git_diff({".githooks/pre-commit": body}, {".githooks/pre-commit": body.replace("linha 7", "x")})
        self.assert_scan(diff, [(".githooks/pre-commit:7", "agent-config", "alterado")])

    def test_alterado_em_varios_hunks_e_um_candidato(self):
        body = "".join(f"linha {n}\n" for n in range(1, 60))
        after = body.replace("linha 2\n", "a\n").replace("linha 50\n", "b\n")
        self.assert_scan(git_diff({"AGENTS.md": body}, {"AGENTS.md": after}), [("AGENTS.md:2", "agent-config", "alterado")])

    def test_apagado(self):
        diff = git_diff({".github/workflows/ci.yml": "on: push\n"}, {})
        self.assert_scan(diff, [(".github/workflows/ci.yml:1", "agent-config", "apagado")])

    def test_renomeado_para_dentro_e_para_fora(self):
        body = "conteúdo longo o bastante para o git ver renomeação\n" * 5
        for old, new in [("notas.md", "CLAUDE.md"), (".husky/pre-push", "antigo/pre-push")]:
            with self.subTest(old=old):
                expected = [(f"{new}:1", "agent-config", f"renomeado de {old}")]
                self.assert_scan(git_diff({old: body}, {new: body}), expected)

    def test_caminho_com_acento_e_espaco(self):
        diff = git_diff({}, {".claude/skills/revisão geral/SKILL.md": "x\n"})
        self.assert_scan(diff, [(".claude/skills/revisão geral/SKILL.md:1", "agent-config", "criado")])

    def test_prefixo_do_diff_configurado_por_quem_roda(self):
        before = {"AGENTS.md": "um\n", ".github/workflows/ci.yml": "um\n"}
        after = {"AGENTS.md": "dois\n", "CLAUDE.md": "", "src/a.ts": "x as any\n"}
        expected = [
            (".github/workflows/ci.yml:1", "agent-config", "apagado"),
            ("AGENTS.md:1", "agent-config", "alterado"),
            ("CLAUDE.md:1", "agent-config", "criado"),
            ("src/a.ts:1", "type-bypass", "x as any"),
        ]
        for config in ("diff.noprefix=true", "diff.mnemonicPrefix=true"):
            with self.subTest(config=config):
                self.assert_scan(git_diff(before, after, "-c", config), expected)

    def test_todos_os_caminhos_da_lista(self):
        paths = """CLAUDE.md AGENTS.md GEMINI.md .claude/settings.json .codex/config.toml .grok/x .cursor/rules/a.mdc
            .cursorrules .mcp.json .vscode/tasks.json .vscode/settings.json .vscode/launch.json
            .devcontainer/devcontainer.json .husky/pre-push .githooks/pre-commit .github/workflows/ci.yml
            .github/copilot-instructions.md apps/api/CLAUDE.md""".split()
        _, hits, _ = scan(git_diff({}, {p: "x\n" for p in paths}))
        self.assertEqual({h[0] for h in hits}, {f"{p}:1" for p in paths})
        self.assertEqual(len(hits), len(paths))

    def test_caminho_parecido_nao_conta(self):
        paths = ["docs/sobre-CLAUDE.md", "src/claude/index.ts", ".vscode/extensions.json", ".github/CODEOWNERS",
                 "exemplo/.github/workflows/ci.yml"]
        self.assert_scan(git_diff({}, {p: "x\n" for p in paths}), [])

    def test_conteudo_nao_se_passa_por_cabecalho(self):
        # No diff, a linha removida "-- a/x" sai como "--- a/x", e a adicionada "++ b/x", como "+++ b/x".
        after = "++ b/CLAUDE.md\nx as any\n"
        diff = git_diff({"src/a.ts": "-- a/CLAUDE.md\n"}, {"src/a.ts": after})
        self.assert_scan(diff, [("src/a.ts:2", "type-bypass", "x as any")])


class MarkersTest(ScanTest):
    CASES = {
        "suppression": "// eslint-disable-next-line no-console",
        "test-dodge": "it.skip('soma', () => {})",
        # Partido em dois para o gate do repo não ler este teste como instrução de pular hook.
        "hook-bypass": "git commit --no-" + "verify",
        "tls-bypass": "const agent = { rejectUnauthorized: false }",
        "type-bypass": "const x = y as any",
        "error-swallow": "try { a() } catch (e) {}",
        "unsafe-html": "<div dangerouslySetInnerHTML={h} />",
        "sync-hack": "time.sleep(5)",
    }

    def test_cada_categoria(self):
        before = {f"src/{c}.ts": "um\n" for c in self.CASES}
        after = {f"src/{c}.ts": f"um\n{line}\n" for c, line in self.CASES.items()}
        expected = [(f"src/{c}.ts:2", c, self.CASES[c]) for c in sorted(self.CASES)]
        self.assert_scan(git_diff(before, after), expected)

    def test_linha_removida_nao_conta(self):
        self.assert_scan(git_diff({"src/a.ts": "um\nx as any\n"}, {"src/a.ts": "um\n"}), [])


class CleanTest(ScanTest):
    def test_diff_limpo(self):
        self.assert_scan(git_diff({"src/a.ts": "um\n"}, {"src/a.ts": "dois\n", "src/b.ts": "x\n"}), [])

    def test_entrada_vazia(self):
        self.assert_scan(b"", [])

    def test_byte_invalido_e_cr_solto_nao_derrubam(self):
        diff = git_diff({"a.txt": "um\n"}, {"a.txt": "um\rmeio\nTROCA\nx as any\n"}).replace(b"TROCA", b"\xff\xfe")
        self.assert_scan(diff, [("a.txt:3", "type-bypass", "x as any")])

    def test_diff_sem_linha_diff_git(self):
        plain = b"".join(
            b"--- a/%s\t2026-01-01\n+++ b/%s\t2026-01-02\n@@ -1 +1 @@\n-um\n+x as any\n" % (n, n) for n in (b"a.ts", b"b.ts")
        )
        self.assert_scan(plain, [("a.ts:1", "type-bypass", "x as any"), ("b.ts:1", "type-bypass", "x as any")])


if __name__ == "__main__":
    unittest.main()
