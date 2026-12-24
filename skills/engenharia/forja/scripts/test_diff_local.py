import os, shutil, subprocess, tempfile, unittest, sys

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "diff_local.py")

def env_limpo():
    # GIT_DIR e afins herdados fariam o setUp mexer em outro repositório
    return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}

def sh(cwd, *a):
    subprocess.run(a, cwd=cwd, check=True, capture_output=True, env=env_limpo())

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

    def run_(self, *a, cwd=None, env=None):
        return subprocess.run([sys.executable, SCRIPT, "--base", "main", *a], cwd=cwd or self.d,
                              capture_output=True, text=True, env=env or env_limpo())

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
        r = self.run_()
        self.assertEqual(r.returncode, 1)  # não rastreado e não ignorado: reprova sem ler
        self.assertIn(".env\tarquivo proibido", r.stdout)
        self.assertNotIn("aaaa", r.stdout + r.stderr)
        self.assertNotIn("aaaa", self.run_("--diff").stdout)

    def test_env_ignorado_nao_reprova(self):
        self.w(".gitignore", ".env\n")
        self.w(".env", "TOKEN='" + "a" * 20 + "'\n")
        self.assertEqual(self.run_().returncode, 0)

    def test_credentials_json_untracked_reprova(self):
        self.w("credentials.json", '{"k": "segredo-de-teste-999"}\n')
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("credentials.json\tarquivo proibido", r.stdout)
        self.assertNotIn("segredo-de-teste", r.stdout + r.stderr)

    def test_diff_com_saida_ascii(self):
        with open(os.path.join(self.d, "novo.txt"), "wb") as f:
            f.write("caf\xe9 \u00e7\n".encode("latin-1", "replace"))
        r = self.run_("--diff", env=dict(env_limpo(), PYTHONIOENCODING="ascii"))
        self.assertEqual(r.returncode, 0)
        self.assertNotIn("Traceback", r.stderr)
        self.assertIn("+++ b/novo.txt", r.stdout)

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

    def test_caminho_nao_ascii_proibido_e_untracked(self):
        os.makedirs(os.path.join(self.d, "ação"))
        self.w("ação/.env", "X=valor-de-teste-acento\n")
        sh(self.d, "git", "add", "-f", "ação/.env")
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("ação/code.txt", "k = " + chave + "\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("ação/.env\tarquivo proibido", r.stdout)
        self.assertIn("ação/code.txt:1\tAWS access key", r.stdout)
        d = self.run_("--diff")
        self.assertNotIn("valor-de-teste", d.stdout + d.stderr)

    def test_rename_de_env_nao_vaza_origem(self):
        self.w(".env", "X=valor-de-teste-rename\nY=1\n")
        sh(self.d, "git", "add", "-f", ".env"); sh(self.d, "git", "commit", "-qm", "env")
        sh(self.d, "git", "mv", ".env", "config.txt")
        self.w("config.txt", "X=valor-de-teste-rename\nY=2\n")
        sh(self.d, "git", "add", "config.txt")
        r, d = self.run_(), self.run_("--diff")
        self.assertEqual(r.returncode, 1)
        self.assertIn(".env\tarquivo proibido", r.stdout)
        self.assertEqual(d.returncode, 1)
        self.assertNotIn("a/.env", d.stdout)

    def test_rename_entre_permitidos_preservado(self):
        self.w("a.txt", "um\ndois\n")
        sh(self.d, "git", "add", "a.txt"); sh(self.d, "git", "commit", "-qm", "a")
        sh(self.d, "git", "mv", "a.txt", "b.txt")
        self.w("b.txt", "um\ndois\ntres\n")
        self.assertEqual(self.run_().returncode, 0)
        self.assertIn("+tres", self.run_("--diff").stdout)

    def test_untracked_fora_do_subdiretorio(self):
        os.makedirs(os.path.join(self.d, "sub"))
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("raiz.txt", "k = " + chave + "\n")
        r = self.run_(cwd=os.path.join(self.d, "sub"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("raiz.txt:1\tAWS access key", r.stdout)

    def test_symlink_nao_segue_para_env(self):
        self.w(".gitignore", ".env\n")
        self.w(".env", "X=valor-de-teste-link\n")
        os.symlink(".env", os.path.join(self.d, "config.txt"))
        sh(self.d, "git", "add", "config.txt"); sh(self.d, "git", "reset", "-q")
        r = self.run_("--diff")
        self.assertNotIn("valor-de-teste", r.stdout + r.stderr)
        self.assertEqual(self.run_().returncode, 0)

    def test_linha_adicionada_que_comeca_com_mais_mais(self):
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("base.txt", "ok\n++n; k = \"" + chave + "\";\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("base.txt:2\tAWS access key", r.stdout)

    def test_diff_external_quebrado_nao_vira_verde(self):
        sh(self.d, "git", "config", "diff.external", "/programa/que/nao/existe")
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("base.txt", "ok\nk = " + chave + "\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("base.txt:2\tAWS access key", r.stdout)

    def test_falha_do_git_sai_com_2(self):
        fora = tempfile.mkdtemp()
        try:
            r = self.run_(cwd=fora)
            self.assertEqual(r.returncode, 2)
            self.assertNotIn("Traceback", r.stderr)
        finally:
            shutil.rmtree(fora, ignore_errors=True)

    def test_base_invalida_sai_com_2_em_stderr(self):
        r = subprocess.run([sys.executable, SCRIPT, "--base", "ref-que-nao-existe"], cwd=self.d,
                           capture_output=True, text=True, env=env_limpo())
        self.assertEqual(r.returncode, 2)
        self.assertIn("base não resolvida", r.stderr)
        self.assertEqual(r.stdout, "")

    def test_git_dir_herdado_nao_desvia_o_repositorio(self):
        outro = tempfile.mkdtemp()
        try:
            sh(outro, "git", "init", "-q", "-b", "main")
            chave = "AKIA" + "ABCDEFGHIJKLMNOP"
            self.w("novo.txt", "k = " + chave + "\n")
            env = dict(env_limpo(), GIT_DIR=os.path.join(outro, ".git"), GIT_WORK_TREE=outro)
            r = self.run_(env=env)
            self.assertEqual(r.returncode, 1)
            self.assertIn("novo.txt:1\tAWS access key", r.stdout)
        finally:
            shutil.rmtree(outro, ignore_errors=True)

    def test_untracked_latin1_nao_e_omitido(self):
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        with open(os.path.join(self.d, "novo.txt"), "wb") as f:
            f.write(("x\xe9\nk = " + chave + "\n").encode("latin-1"))
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("novo.txt:2\tAWS access key", r.stdout)
        self.assertIn("+k = ", self.run_("--diff").stdout)

    def test_color_ui_always_nao_quebra_o_parser(self):
        sh(self.d, "git", "config", "color.ui", "always")
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("base.txt", "ok\nk = " + chave + "\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("base.txt:2\tAWS access key", r.stdout)
        self.assertNotIn("\x1b[", self.run_("--diff").stdout)

    def test_form_feed_dentro_da_linha_nao_quebra_hunk(self):
        chave = "AKIA" + "ABCDEFGHIJKLMNOP"
        self.w("base.txt", "ok\nx\fnoise\nk=" + chave + "\n")
        r = self.run_()
        self.assertEqual(r.returncode, 1)
        self.assertIn("base.txt:3\tAWS access key", r.stdout)

    def test_atribuicao_suspeita_linear(self):
        import time
        self.w("base.txt", "ok\n" + "secret" * 8000 + "\n")
        t = time.time()
        r = self.run_()
        self.assertEqual(r.returncode, 0)
        self.assertLess(time.time() - t, 5)

    def test_atribuicao_com_hifen_e_sufixo(self):
        self.w("base.txt", "ok\nclient-secret_x = 'abcdefgh1234'\n")
        self.assertEqual(self.run_().returncode, 1)
        self.w("base.txt", "ok\ncor = 'abcdefgh1234'\n")
        self.assertEqual(self.run_().returncode, 0)

if __name__ == "__main__":
    unittest.main()
