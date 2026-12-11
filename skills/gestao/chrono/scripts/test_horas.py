"""Testes da skill chrono com históricos sintéticos (Claude, Codex, Grok, Gemini). Rodar: python3 -B -m unittest test_horas -v"""
import datetime as dt, json, os, shutil, sqlite3, sys, tempfile, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ['CHRONO_EMPRESAS'] = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'empresas.example.json')
import horas

_DIRS = []

def mk():
    d = tempfile.mkdtemp()
    _DIRS.append(d)
    return d

def tearDownModule():
    for d in _DIRS:
        shutil.rmtree(d, ignore_errors=True)

UTC = dt.timezone.utc

def T(h, m, s=0, day=1):
    # horário de Brasília (UTC-3) em 2026-12-<day>
    return dt.datetime(2026, 12, day, h, m, s, tzinfo=horas.SP).astimezone(UTC)

def ev(kind, t, text=None):
    e = {'type': kind, 'timestamp': t.strftime('%Y-%m-%dT%H:%M:%S.000Z'), 'sessionId': 'x'}
    if kind == 'user':
        e['message'] = {'role': 'user', 'content': [{'type': 'text', 'text': text or 'ok'}]}
    else:
        e['message'] = {'role': 'assistant', 'content': [{'type': 'text', 'text': 'feito'}]}
    return json.dumps({'parentUuid': None, 'isSidechain': False, **{k: v for k, v in e.items() if k != 'type'}, 'type': kind}, separators=(',', ':'), ensure_ascii=False)

def wr(path, text):
    with open(path, 'w') as f:
        f.write(text)

def worker(root, folder, sid, title, times):
    d = os.path.join(root, folder)
    os.makedirs(d, exist_ok=True)
    first = 'You are working inside Orca.\n=== TASK ===\n' + title + '\nmais texto'
    lines = [ev('user', times[0], first)] + [ev('assistant', t) for t in times[1:]]
    wr(os.path.join(d, sid + '.jsonl'), '\n'.join(lines) + '\n')

def load(out):
    with open(os.path.join(out, 'proposta-lancamentos.json')) as f:
        return json.load(f)

def run(root, extra=None, **kw):
    out = mk()
    argv = ['--inicio', '2026-12-01', '--fim', '2026-12-02', '--empresa', 'acme', '--saida', out, '--raiz', root] + (extra or [])
    assert horas.main(argv) == 0
    return load(out)

ORDEM = 'You are working inside Orca.\n=== TASK ===\n%s\nmais texto'

def iso_ms(t):
    return t.strftime('%Y-%m-%dT%H:%M:%S.000Z')

def codex_session(root, uuid, cwd, title, times):
    """Rollout sintético do Codex: session_meta, injeção de AGENTS.md, ordem do usuário e itens do modelo."""
    d = os.path.join(root, '2026', '12', '01')
    os.makedirs(d, exist_ok=True)
    rows = [{'timestamp': iso_ms(times[0]), 'type': 'session_meta', 'payload': {'id': uuid, 'cwd': cwd}},
            {'timestamp': iso_ms(times[0]), 'type': 'response_item', 'payload': {'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': '# AGENTS.md instructions for x'}]}},
            {'timestamp': iso_ms(times[0]), 'type': 'response_item', 'payload': {'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': ORDEM % title}]}}]
    rows += [{'timestamp': iso_ms(t), 'type': 'response_item', 'payload': {'type': 'function_call', 'name': 'x'}} for t in times[1:]]
    # ruído que não é atividade: token_count e mensagem de developer 40 min depois
    rows += [{'timestamp': iso_ms(times[-1] + dt.timedelta(minutes=40)), 'type': 'event_msg', 'payload': {'type': 'token_count'}},
             {'timestamp': iso_ms(times[-1] + dt.timedelta(minutes=41)), 'type': 'response_item', 'payload': {'type': 'message', 'role': 'developer', 'content': []}}]
    wr(os.path.join(d, 'rollout-2026-12-01T10-00-00-%s.jsonl' % uuid), '\n'.join(json.dumps(r, separators=(',', ':')) for r in rows) + '\n')

def grok_session(root, enc_cwd, sid, cwd, title, times):
    pd = os.path.join(root, enc_cwd)
    sd = os.path.join(pd, sid)
    os.makedirs(sd, exist_ok=True)
    wr(os.path.join(sd, 'summary.json'), json.dumps({'info': {'id': sid, 'cwd': cwd}}))
    ups = [{'timestamp': str(int(t.timestamp())), 'timestamp_us': str(int(t.timestamp() * 1e6)), 'method': '_x.ai/session/update',
            'params': {'sessionId': sid, 'update': {'sessionUpdate': 'tool_call'}}} for t in times]
    # hook_execution 30 min depois não é atividade
    ups.append({'timestamp': '0', 'timestamp_us': str(int((times[-1] + dt.timedelta(minutes=30)).timestamp() * 1e6)),
                'method': 'x', 'params': {'update': {'sessionUpdate': 'hook_execution'}}})
    wr(os.path.join(sd, 'updates.jsonl'), '\n'.join(json.dumps(u) for u in ups) + '\n')
    wr(os.path.join(pd, 'prompt_history.jsonl'), json.dumps({'timestamp': times[0].strftime('%Y-%m-%dT%H:%M:%S.000000Z'), 'session_id': sid, 'prompt': ORDEM % title}) + '\n')

def pb_varint(n):
    out = b''
    while True:
        b = n & 0x7f
        n >>= 7
        out += bytes([b | (0x80 if n else 0)])
        if not n:
            return out

def pb_field(f, w, v):
    k = pb_varint((f << 3) | w)
    if w == 0:
        return k + pb_varint(v)
    return k + pb_varint(len(v)) + v

def pb_stamp(t):
    return pb_field(1, 2, pb_field(1, 0, int(t.timestamp())) + pb_field(2, 0, 123000000))

def gemini_session(root, cid, cwd, title, times):
    """Conversa sintética do Antigravity: conversations/<id>.db (steps) + conversation_summaries.db ao lado."""
    cdir = os.path.join(root, 'conversations')
    os.makedirs(cdir, exist_ok=True)
    db = sqlite3.connect(os.path.join(cdir, cid + '.db'))
    db.execute('create table steps (idx integer primary key, step_type integer, metadata blob, step_payload blob)')
    db.execute('insert into steps values (0, 14, ?, ?)', (pb_stamp(times[0]), pb_field(1, 2, (ORDEM % title).encode()) + pb_field(5, 2, os.urandom(16))))
    for n, t in enumerate(times[1:], 1):
        db.execute('insert into steps values (?, 132, ?, ?)', (n, pb_stamp(t), b''))
    db.commit(); db.close()
    sm = sqlite3.connect(os.path.join(root, 'conversation_summaries.db'))
    sm.execute('create table if not exists conversation_summaries (conversation_id text, workspace_uris text)')
    sm.execute('insert into conversation_summaries values (?, ?)', (cid, json.dumps(['file://' + cwd])))
    sm.commit(); sm.close()

def run_ag(roots, extra=None, **kw):
    """roots: dict agente->pasta; passa só as raízes sintéticas (nunca lê o histórico real da máquina)."""
    out = mk()
    argv = ['--inicio', '2026-12-01', '--fim', '2026-12-02', '--empresa', 'acme', '--saida', out]
    for k, v in roots.items():
        argv += ['--raiz' + ('' if k == 'claude' else '-' + k), v]
    assert horas.main(argv + (extra or [])) == 0
    return load(out), out

class Base(unittest.TestCase):
    def setUp(self):
        self.root = mk()

class Corte(Base):
    def test_pausa_maior_que_10_min_quebra(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 corrigir algo',
               [T(10, 0), T(10, 8), T(10, 18), T(10, 29), T(10, 35)])
        js = run(self.root)
        ls = [(l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos']]
        # 10:00..10:18 contínuo (gaps 8 e 10 min); 10:29 abre outro (gap 11 min): 10:29..10:35
        self.assertEqual(ls, [('10:00', '10:18'), ('10:29', '10:35')])
        self.assertTrue(all(l['task'] == 'ACME-100' for l in js['lancamentos']))

class Sobreposicao(Base):
    def test_janela_comum_dividida_entre_tasks_da_mesma_empresa(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 5), T(10, 10)])
        worker(self.root, '-Users-x-orca-workspaces-api-b', 'bbbbbbbb-2', 'ACME-200 b', [T(10, 0), T(10, 5), T(10, 10)])
        js = run(self.root)
        got = sorted((l['task'], l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos'])
        self.assertEqual(got, [('ACME-100', '10:00', '10:05'), ('ACME-200', '10:05', '10:10')])
        self.assertAlmostEqual(sum(l['duracao_min'] for l in js['lancamentos']), 10.0, places=1)

    def test_mesma_task_em_duas_sessoes_conta_uma_vez(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        worker(self.root, '-Users-x-orca-workspaces-app-web-b', 'bbbbbbbb-2', 'ACME-100 b', [T(10, 0), T(10, 10)])
        js = run(self.root)
        self.assertAlmostEqual(sum(l['duracao_min'] for l in js['lancamentos']), 10.0, places=1)

    def test_empresas_diferentes_nao_se_recortam(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        worker(self.root, '-Users-x-orca-workspaces-beta-b', 'bbbbbbbb-2', 'BETA-9 b', [T(10, 0), T(10, 10)])
        out = mk()
        horas.main(['--inicio', '2026-12-01', '--fim', '2026-12-02', '--saida', out, '--raiz', self.root])
        js = load(out)
        by = {l['empresa']: l['duracao_min'] for l in js['lancamentos']}
        self.assertEqual(by, {'acme': 10.0, 'beta': 10.0})

class Pendencia(Base):
    def test_sessao_sem_task_vai_para_pendencia(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'Ajustar uma coisa sem citar task', [T(11, 0), T(11, 10)])
        js = run(self.root)
        self.assertEqual(js['lancamentos'], [])
        self.assertEqual(len(js['pendencias']), 1)
        self.assertEqual(js['pendencias'][0]['sessao'], 'claude:aaaaaaaa')

    def test_mapa_liga_sessao_sem_id(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'Ajustar uma coisa', [T(11, 0), T(11, 10)])
        mapa = os.path.join(mk(), 'm.csv')
        wr(mapa, 'id_sessao,item,task,descricao\nclaude:aaaaaaaa,5,ACME-300,Descricao curada\n')
        js = run(self.root, ['--mapa', mapa])
        self.assertEqual([(l['task'], l['descricao']) for l in js['lancamentos']], [('ACME-300', 'Descricao curada')])

    def test_url_do_clickup_com_id_customizado(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'Ver https://app.clickup.com/t/1234567/ACME-777 agora', [T(11, 0), T(11, 10)])
        js = run(self.root)
        self.assertEqual(js['lancamentos'][0]['task'], 'ACME-777')

class Existentes(Base):
    def test_nao_repete_intervalo_ja_lancado(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10), T(10, 20)])
        ex = os.path.join(mk(), 'e.json')
        ms = lambda t: int(t.timestamp() * 1000)
        wr(ex, json.dumps([{'task': 'ACME-100', 'start': str(ms(T(10, 5))), 'end': str(ms(T(10, 12)))}]))
        js = run(self.root, ['--lancamentos', ex])
        got = sorted((l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos'])
        self.assertEqual(got, [('10:00', '10:05'), ('10:12', '10:20')])
        self.assertAlmostEqual(js['ja_lancado_removido'][0]['minutos'], 7.0, places=1)

    def test_lancamento_de_outra_empresa_nao_desconta(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        ex = os.path.join(mk(), 'e.json')
        ms = lambda t: int(t.timestamp() * 1000)
        wr(ex, json.dumps([{'task': 'BETA-5', 'start': str(ms(T(10, 0))), 'end': str(ms(T(10, 10)))}]))
        js = run(self.root, ['--lancamentos', ex])
        self.assertAlmostEqual(sum(l['duracao_min'] for l in js['lancamentos']), 10.0, places=1)

class Dono(Base):
    def test_tempo_do_dono_e_dia_em_sao_paulo(self):
        d = os.path.join(self.root, '-Users-x--orca-bots-acme')
        os.makedirs(d)
        # 21:50 e 22:00 em Brasília = 00:50 e 01:00 UTC do dia seguinte: o dia certo é 01/12
        lines = [ev('user', T(21, 50), 'olhe a ACME-100'), ev('assistant', T(21, 51)), ev('user', T(22, 0), 'e a ACME-100 de novo')]
        wr(os.path.join(d, 'cccccccc-3.jsonl'), '\n'.join(lines) + '\n')
        js = run(self.root)
        self.assertEqual(len(js['tempo_dono']), 1)
        o = js['tempo_dono'][0]
        self.assertEqual((o['inicio'][:10], o['minutos'], o['mensagens']), ('2026-12-01', 10.0, 2))

    def test_mensagem_isolada_fica_marcada_como_duvida(self):
        d = os.path.join(self.root, '-Users-x--orca-bots-acme')
        os.makedirs(d)
        wr(os.path.join(d, 'cccccccc-3.jsonl'), ev('user', T(9, 0), 'oi ACME-100') + '\n')
        js = run(self.root)
        self.assertEqual(js['tempo_dono'][0]['minutos'], 0.0)
        self.assertIn('isolada', js['tempo_dono'][0]['duvida'])

class Agentes(Base):
    HP = '/w/x/orca/workspaces/app-web/a'

    def test_codex_corte_task_e_empresa_pela_pasta(self):
        cx = mk()
        # 10:00..10:18 contínuo (gaps 8 e 10); 10:29 abre outro intervalo; token_count e developer 40 min depois não contam
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0d1', self.HP, 'ACME-100 corrigir',
                      [T(10, 0), T(10, 8), T(10, 18), T(10, 29), T(10, 35)])
        js, out = run_ag({'codex': cx})
        self.assertEqual([(l['inicio'][11:16], l['fim'][11:16], l['task'], l['agente']) for l in js['lancamentos']],
                         [('10:00', '10:18', 'ACME-100', 'codex'), ('10:29', '10:35', 'ACME-100', 'codex')])
        self.assertEqual(js['pendencias'], [])

    def test_codex_sem_task_vira_pendencia_com_agente(self):
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0d2', self.HP, 'ajustar sem citar task', [T(11, 0), T(11, 10)])
        js, out = run_ag({'codex': cx})
        self.assertEqual(js['lancamentos'], [])
        self.assertEqual([(p['agente'], p['sessao']) for p in js['pendencias']], [('codex', 'codex:0000c0d2')])

    def test_grok_task_do_prompt_hook_nao_conta_e_empresa_pela_pasta(self):
        gk = mk()
        grok_session(gk, '%2FUsers%2Fx%2Forca%2Fworkspaces%2Fapp-web%2Fa', '01a10000-bbbb-7000-8000-00000000a0b1', self.HP,
                     'ACME-200 outra coisa', [T(9, 0), T(9, 5), T(9, 12)])
        js, out = run_ag({'grok': gk})
        self.assertEqual([(l['inicio'][11:16], l['fim'][11:16], l['task'], l['agente']) for l in js['lancamentos']],
                         [('09:00', '09:12', 'ACME-200', 'grok')])

    def test_gemini_antigravity_task_pelo_texto_do_usuario_e_pasta_pelo_resumo(self):
        gm = mk()
        gemini_session(gm, '01a20000-cccc-7000-8000-00000000d0d1', self.HP, 'ACME-300 ajuste', [T(14, 0), T(14, 4), T(14, 9)])
        js, out = run_ag({'gemini': os.path.join(gm, 'conversations')})
        self.assertEqual([(l['inicio'][11:16], l['fim'][11:16], l['task'], l['agente']) for l in js['lancamentos']],
                         [('14:00', '14:09', 'ACME-300', 'gemini')])

    def test_claude_e_codex_sobrepostos_na_mesma_empresa_sao_recortados(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 5), T(10, 10)])
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0d3', self.HP, 'ACME-200 b', [T(10, 0), T(10, 5), T(10, 10)])
        js, out = run_ag({'claude': self.root, 'codex': cx})
        got = sorted((l['task'], l['inicio'][11:16], l['fim'][11:16], l['agente']) for l in js['lancamentos'])
        self.assertEqual(got, [('ACME-100', '10:00', '10:05', 'claude'), ('ACME-200', '10:05', '10:10', 'codex')])
        self.assertAlmostEqual(sum(l['duracao_min'] for l in js['lancamentos']), 10.0, places=1)

    def test_mesma_task_em_agentes_diferentes_conta_uma_vez(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        gk = mk()
        grok_session(gk, 'p', '01a10000-bbbb-7000-8000-00000000a0b2', self.HP, 'ACME-100 b', [T(10, 0), T(10, 10)])
        js, out = run_ag({'claude': self.root, 'grok': gk})
        self.assertAlmostEqual(sum(l['duracao_min'] for l in js['lancamentos']), 10.0, places=1)
        self.assertEqual(js['lancamentos'][0]['agente'], 'claude+grok')

    def test_empresas_diferentes_entre_agentes_nao_se_recortam(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0d4', '/w/x/orca/workspaces/beta/b', 'BETA-9 b', [T(10, 0), T(10, 10)])
        out = mk()
        horas.main(['--inicio', '2026-12-01', '--fim', '2026-12-02', '--saida', out, '--raiz', self.root, '--raiz-codex', cx])
        by = {l['empresa']: l['duracao_min'] for l in load(out)['lancamentos']}
        self.assertEqual(by, {'acme': 10.0, 'beta': 10.0})

    def test_filtro_agentes_e_coluna_agente_nas_saidas(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0d5', self.HP, 'ACME-200 b', [T(12, 0), T(12, 10)])
        js, out = run_ag({'claude': self.root, 'codex': cx}, ['--agentes', 'codex'])
        self.assertEqual([l['agente'] for l in js['lancamentos']], ['codex'])
        import csv
        for nome in ('sessoes.csv', 'proposta-lancamentos.csv'):
            with open(os.path.join(out, nome)) as f:
                self.assertIn('agente', csv.DictReader(f).fieldnames)
        with open(os.path.join(out, 'proposta-lancamentos.md')) as f:
            self.assertIn('| Task | Agente |', f.read())

    def test_sessoes_aceita_fim_do_uuid_e_mapa_com_prefixo_do_agente(self):
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0d6', self.HP, 'ajustar sem citar task', [T(11, 0), T(11, 10)])
        mapa = os.path.join(mk(), 'm.csv')
        wr(mapa, 'id_sessao,item,task,descricao\ncodex:0000c0d6,5,ACME-300,Descricao curada\n')
        js, out = run_ag({'codex': cx}, ['--mapa', mapa, '--sessoes', '0000c0d6'])
        self.assertEqual([(l['task'], l['descricao']) for l in js['lancamentos']], [('ACME-300', 'Descricao curada')])

    def test_dia_de_sao_paulo_no_tempo_do_dono_de_sessao_direta_do_codex(self):
        cx = mk()
        d = os.path.join(cx, '2026', '12', '01')
        os.makedirs(d)
        rows = [{'timestamp': iso_ms(T(21, 50)), 'type': 'response_item', 'payload': {'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': 'veja a ACME-100'}]}},
                {'timestamp': iso_ms(T(22, 0)), 'type': 'response_item', 'payload': {'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': 'de novo ACME-100'}]}},
                {'timestamp': iso_ms(T(21, 0)), 'type': 'session_meta', 'payload': {'cwd': self.HP}}]
        wr(os.path.join(d, 'rollout-2026-12-01T21-50-00-01a00000-aaaa-7000-8000-00000000c0d7.jsonl'), '\n'.join(json.dumps(r, separators=(',', ':')) for r in rows) + '\n')
        js, out = run_ag({'codex': cx})
        o = js['tempo_dono'][0]
        self.assertEqual((o['inicio'][:10], o['minutos'], o['agente']), ('2026-12-01', 10.0, 'codex'))

class Regressoes(Base):
    HP = '/w/x/orca/workspaces/app-web/a'

    def _existing(self, rows):
        ex = os.path.join(mk(), 'e.json')
        wr(ex, json.dumps(rows))
        return ex

    def test_duracao_em_ms_de_1_min_nao_vira_16_horas(self):
        a = horas.to_dt(1764583200000)
        ex = self._existing([{'task': 'ACME-100', 'start': 1764583200000, 'duration': 60000}])
        rows, avisos = horas.load_existing(ex, horas.load_empresas(None), horas.id_regex(horas.load_empresas(None)))
        self.assertEqual((rows[0]['end'] - rows[0]['start']).total_seconds(), 60)
        self.assertEqual(a, rows[0]['start'])

    def test_id_bruto_existente_resolvido_por_ids_clickup_e_data_invalida_vira_aviso(self):
        cfg = horas.load_empresas(None)
        horas.CU_MAP.clear()
        horas.CU_MAP['86a1b2c3d'] = 'ACME-5'
        try:
            ex = self._existing([{'task': '86a1b2c3d', 'start': 1764583200000, 'end': 1764583800000},
                                 {'task': 'ACME-1', 'start': 'lixo', 'end': 'lixo'}])
            rows, avisos = horas.load_existing(ex, cfg, horas.id_regex(cfg))
        finally:
            horas.CU_MAP.clear()
        self.assertEqual((len(rows), rows[0]['empresa']), (1, 'acme'))
        self.assertEqual(len(avisos), 1)

    def test_id_bruto_sem_mapeamento_vai_para_pendencia_e_nao_para_lancamento(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'Ver https://app.clickup.com/t/1234567/86a1b2c3d agora', [T(11, 0), T(11, 10)])
        js = run(self.root)
        self.assertEqual(js['lancamentos'], [])
        self.assertIn('sem mapeamento', js['pendencias'][0]['motivo'])

    def test_sessao_que_cruza_o_inicio_da_janela_mantem_a_task(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 virada', [T(23, 55, day=1), T(0, 5, day=2), T(0, 15, day=2)])
        out = mk()
        horas.main(['--inicio', '2026-12-02', '--fim', '2026-12-03', '--empresa', 'acme', '--saida', out, '--raiz', self.root])
        js = load(out)
        self.assertEqual([(l['task'], l['inicio'][11:16]) for l in js['lancamentos']], [('ACME-100', '00:05')])

    def test_mensagem_de_sistema_nao_estende_o_intervalo(self):
        d = os.path.join(self.root, '-Users-x-orca-workspaces-app-web-a')
        os.makedirs(d)
        first = 'You are working inside Orca.\n=== TASK ===\nACME-100 x\nmais'
        lines = [ev('user', T(10, 0), first), ev('assistant', T(10, 5)), ev('user', T(10, 12), '<task-notification>fim</task-notification>')]
        wr(os.path.join(d, 'aaaaaaaa-1.jsonl'), '\n'.join(lines) + '\n')
        js = run(self.root)
        self.assertEqual([(l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos']], [('10:00', '10:05')])  # a notificação de 10:12 (7 min depois) não estende nem abre bloco

    def test_timestamp_dentro_do_conteudo_nao_vira_horario_do_evento(self):
        d = os.path.join(self.root, '-Users-x-orca-workspaces-app-web-a')
        os.makedirs(d)
        e = {'message': {'role': 'assistant', 'content': [{'type': 'text', 'text': '{"timestamp":"2026-12-01T01:00:00.000Z"}'}]},
             'type': 'assistant', 'timestamp': iso_ms(T(10, 5))}
        first = 'You are working inside Orca.\n=== TASK ===\nACME-100 x\nmais'
        wr(os.path.join(d, 'aaaaaaaa-1.jsonl'), '\n'.join([ev('user', T(10, 0), first), json.dumps(e), ev('assistant', T(10, 9))]) + '\n')
        js = run(self.root)
        self.assertEqual([(l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos']], [('10:00', '10:09')])  # o horário falso do conteúdo é ignorado

    def test_dono_digitando_sem_resposta_do_agente_nao_gera_lancamento(self):
        d = os.path.join(self.root, '-Users-x-orca-bots-acme')
        os.makedirs(d)
        wr(os.path.join(d, 'cccccccc-3.jsonl'), '\n'.join([ev('user', T(9, 0), 'oi ACME-100'), ev('user', T(9, 5), 'e ACME-100')]) + '\n')
        js = run(self.root)
        self.assertEqual(js['lancamentos'], [])
        self.assertEqual(js['tempo_dono'][0]['mensagens'], 2)

    def test_chat_com_id_na_mensagem_do_orca_que_dispara_o_trabalho_acha_a_task(self):
        d = os.path.join(self.root, '-Users-x-orca-bots-acme')
        os.makedirs(d)
        lines = [ev('user', T(8, 0), 'bom dia'), ev('user', T(9, 0), '──── From: worker ──── ACME-100 pronto'), ev('assistant', T(9, 0, 2)), ev('assistant', T(9, 6))]
        wr(os.path.join(d, 'cccccccc-3.jsonl'), '\n'.join(lines) + '\n')
        js = run(self.root)
        self.assertEqual([(l['task'], l['inicio'][11:16]) for l in js['lancamentos']], [('ACME-100', '09:00')])

    def test_injecao_de_contexto_do_codex_nao_conta_como_atividade(self):
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0e1', self.HP, 'ACME-100 x', [T(10, 0), T(10, 5)])
        js, out = run_ag({'codex': cx})
        # a injeção de AGENTS.md em 10:00 e a ordem não ampliam o intervalo além do trabalho do modelo
        self.assertEqual([(l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos']], [('10:00', '10:05')])

    def test_sessoes_filtra_so_a_saida_e_recorte_considera_as_outras(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 5), T(10, 10)])
        cx = mk()
        codex_session(cx, '01a00000-aaaa-7000-8000-00000000c0e2', self.HP, 'ACME-200 b', [T(10, 0), T(10, 5), T(10, 10)])
        js, out = run_ag({'claude': self.root, 'codex': cx}, ['--sessoes', 'codex:0000c0e2'])
        self.assertEqual([(l['task'], l['inicio'][11:16], l['fim'][11:16]) for l in js['lancamentos']], [('ACME-200', '10:05', '10:10')])

    def test_agentes_parcial_avisa_que_sobreposicao_nao_foi_verificada(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'ACME-100 a', [T(10, 0), T(10, 10)])
        js = run(self.root, ['--agentes', 'claude'])
        self.assertTrue(any('NÃO foi verificada' in a for a in js['avisos']))

    def test_csv_e_markdown_neutralizam_formula_e_pipe(self):
        self.assertEqual(horas.csv_safe('=1+1'), "'=1+1")
        self.assertEqual(horas.csv_safe('ok'), 'ok')
        self.assertEqual(horas.md_cell('a|b\nc'), 'a/b c')

    def test_sqlite_uri_com_caractere_especial_no_caminho(self):
        d = os.path.join(mk(), 'a?b#c')
        os.makedirs(d)
        db = sqlite3.connect(os.path.join(d, 'x.db')); db.execute('create table t(a)'); db.commit(); db.close()
        c = sqlite3.connect(horas.sqlite_ro(os.path.join(d, 'x.db')), uri=True)
        self.assertEqual(c.execute('select count(*) from t').fetchone()[0], 0)

    def test_mapa_passa_pelo_scrub(self):
        worker(self.root, '-Users-x-orca-workspaces-app-web-a', 'aaaaaaaa-1', 'Ajustar', [T(11, 0), T(11, 10)])
        mapa = os.path.join(mk(), 'm.csv')
        wr(mapa, 'id_sessao,item,task,descricao\nclaude:aaaaaaaa,5,ACME-300,ver ana@x.com.br\n')
        js = run(self.root, ['--mapa', mapa])
        self.assertNotIn('@', js['lancamentos'][0]['descricao'])

    def test_sem_mapa_de_empresas_falha_com_mensagem(self):
        old = {k: os.environ.get(k) for k in ('CHRONO_EMPRESAS', 'HOME')}
        os.environ.pop('CHRONO_EMPRESAS')
        os.environ['HOME'] = mk()
        try:
            with self.assertRaises(SystemExit) as c:
                horas.empresas_path(None)
            self.assertIn('empresas.example.json', str(c.exception))
        finally:
            for k, v in old.items():
                os.environ[k] = v

class Scrub(unittest.TestCase):
    def test_uri_jwt_bearer_e_chaves(self):
        for seg in ('postgres://u:p@h/db', 'eyJhbGciOi.eyJzdWIiOi.abc123', 'Bearer abc.def', 'AKIA' + 'ABCDEFGHIJKLMNOP', 'github_pat_11ABCDEFGHIJKL'):
            self.assertNotIn(seg.split()[-1][:8], horas.scrub('x ' + seg + ' y', []), seg)
    def test_descricao_sem_email_telefone_url(self):
        t = horas.scrub('Falar com ana@x.com.br (11) 91234-5678 em https://a.b/c', [])
        self.assertNotIn('@', t); self.assertNotIn('91234', t); self.assertNotIn('http', t)

if __name__ == '__main__':
    unittest.main()
