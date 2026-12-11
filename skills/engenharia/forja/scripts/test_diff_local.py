import os, shutil, subprocess, tempfile, unittest, sys

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "diff_local.py")

def sh(cwd, *a):
    subprocess.run(a, cwd=cwd, check=True, capture_output=True)

class DiffLocal(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        sh(self.d, "git", "init", "-q", "-b", "main")
        sh(self.d, "git", "config", "user.email", "t@t.t")
        sh(self.d, "git", "config", "user.name", "t")
        self.w("base.txt", "ok\n")
        sh(self.d, "git", "add", "."); sh(self.d, "git", "commit", "-qm", "init")

    def tearDown(self):
        shutil.rmtree(self.d, ignore_errors=True)

    def w(self, name, txt):
        with open(os.path.join(self.d, name), "w") as f:
            f.write(txt)

    def run_(self, *a):
        return subprocess.run([sys.executable, SCRIPT, "--base", "main", *a], cwd=self.d,
                              capture_output=True, text=True)

    def test_limpo(self):
        self.w("a.txt", "nada\n")
        self.assertEqual(self.run_().returncode, 0)

    def test_untracked_e_valor_nao_vaza(self):
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("novo.txt", "x\nk = " + chave + "\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("novo.txt:2\tAWS access key", r.stdout)
        self.assertNotIn(chave, r.stdout + r.stderr)

    def test_modificado_nao_commitado(self):
        self.w("base.txt", "ok\npass" + "word = 'hunter2hunter2'\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("base.txt:2", r.stdout)

    def test_env_nunca_lido(self):
        self.w(".env", "TOKEN='" + "a" * 20 + "'\n")
        self.assertEqual(self.run_().returncode, 0)
        self.assertNotIn("aaaa", self.run_("--diff").stdout)

    def test_diff_inclui_untracked(self):
        self.w("t.spec.ts", "it.only('x')\n")
        out = self.run_("--diff").stdout
        self.assertIn("+++ b/t.spec.ts", out)
        self.assertIn("+it.only('x')", out)

    def test_credentials_json_nao_vaza_no_diff(self):
        self.w("credentials.json", '{"private_key": "segredo-de-teste-123"}\n')
        self.w("service-account.json", '{"k": "segredo-de-teste-456"}\n')
        r = self.run_("--diff")
        self.assertNotIn("segredo-de-teste", r.stdout)

    def test_env_staged_reprova_sem_ler_conteudo(self):
        self.w(".env", "X=valor-de-teste-789\n")
        sh(self.d, "git", "add", "-f", ".env")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn(".env\tarquivo proibido", r.stdout)
        self.assertNotIn("valor-de-teste", r.stdout + r.stderr)
        self.assertNotIn("valor-de-teste", self.run_("--diff").stdout)

    def test_env_example_permitido(self):
        self.w(".env.example", "X=\n")
        sh(self.d, "git", "add", ".env.example")
        self.assertEqual(self.run_().returncode, 0)

    def test_base_invalida_falha(self):
        r = subprocess.run([sys.executable, SCRIPT, "--base", "ref-que-nao-existe"], cwd=self.d,
                           capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        r = subprocess.run([sys.executable, SCRIPT, "--base"], cwd=self.d, capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertNotIn("Traceback", r.stderr)

if __name__ == "__main__":
    unittest.main()
