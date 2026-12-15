#!/usr/bin/env python3
"""Mede as horas dos agentes (Claude Code, Codex, Grok, Gemini/Antigravity) pelo histórico das sessões e gera a proposta de
lançamentos para o ClickUp. Não chama a API do ClickUp e não lê token: quem lança é o agente,
pelo MCP, depois da conferência. Só stdlib. Veja ../SKILL.md.

Uso:
  horas.py --inicio 2026-11-30 --fim 2026-12-09T19:14 --empresa acme --saida DIR \
           [--lancamentos existentes.json] [--lancamentos-dono dono.json] [--mapa mapa.csv]
"""
import argparse, csv, datetime as dt, glob, json, os, re, sys, urllib.parse
from collections import Counter, defaultdict
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError  # Python 3.9+ (em Windows: pip install tzdata)

def set_tz(name):
    global SP
    try:
        SP = ZoneInfo(name)
    except ZoneInfoNotFoundError:
        sys.exit('fuso %r não encontrado (em Windows/containers mínimos: pip install tzdata)' % name)

set_tz("America/Sao_Paulo")
UTC = dt.timezone.utc
HERE = os.path.dirname(os.path.abspath(__file__))

# Mensagens "de usuário" que não são digitadas pelo dono (injeções do Orca, sistema, utilitários).
EXCL = ('[Orca', '<system-reminder>', '──── From:', '<task-notification>', '<local-command',
        '<command-name>', '[Your SOUL', '[Your MEMORY', '[Your memory', 'Name this chat',
        'Generate a short git', 'You are working inside Orca', 'This session is being continued',
        'Base directory for this skill', '[Request interrupted', 'Orca restarted',
        'Your response above was cut off', '[Image: original', '<command-message>',
        'Run the "claude-security', 'Answer only YES or NO', 'Caveat:')
# A ordem de serviço do worker ('You are working inside Orca') é o início real do trabalho: conta como tempo.
EXCL_TEMPO = tuple(x for x in EXCL if x != 'You are working inside Orca')
UTIL = ('Name this chat', 'Generate a short git')
CU_MAP = {}  # id bruto do ClickUp -> id customizado, preenchido por --ids-clickup
TS_RE = re.compile(r'"timestamp":"([^"]+)"')
URL_RE = re.compile(r'app\.clickup\.com/t/(?:\d+/)?([A-Za-z0-9_-]+)')
ITEM_RE = re.compile(r'\bitens?\s+((?:#?\d+(?:\s*(?:,|e|/)\s*)?)+)', re.I)
TAG_RE = re.compile(r'^\s*\[C\d·R\d\]\s*|^\s*C\d·R\d\s+')

# ---------------------------------------------------------------- utilidades de tempo
def parse_ts(s):
    return dt.datetime.fromisoformat(s.replace('Z', '+00:00'))

def parse_arg_time(s):
    """Data/hora sem fuso = America/Sao_Paulo."""
    d = dt.datetime.fromisoformat(s)
    return d.replace(tzinfo=SP) if d.tzinfo is None else d

def loc(t):
    return t.astimezone(SP)

def iso(t):
    return loc(t).isoformat(timespec='seconds')

def fmt(t):
    return loc(t).strftime('%Y-%m-%d %H:%M:%S')

def dur_min(a, b):
    return (b - a).total_seconds() / 60.0

def to_blocks(times, gap_s):
    """Intervalos de atividade: pausa maior que gap_s entre eventos consecutivos quebra o intervalo."""
    out, cur = [], None
    for t in sorted(times):
        if cur and (t - cur[1]).total_seconds() <= gap_s:
            cur[1] = t
            cur[2] += 1
        else:
            if cur:
                out.append(tuple(cur))
            cur = [t, t, 1]
    if cur:
        out.append(tuple(cur))
    return out  # (inicio, fim, n_eventos)

# ---------------------------------------------------------------- empresas e tasks
def empresas_path(path):
    """--empresas, senão $CHRONO_EMPRESAS, senão ~/.config/chrono/empresas.json. O mapa real fica fora do repositório
    (veja ../empresas.example.json)."""
    for p in (path, os.environ.get('CHRONO_EMPRESAS'), os.path.expanduser('~/.config/chrono/empresas.json')):
        if p and os.path.isfile(p):
            return p
    sys.exit('mapa de empresas não encontrado: passe --empresas, defina CHRONO_EMPRESAS ou crie ~/.config/chrono/empresas.json '
             '(modelo em empresas.example.json)')

def load_empresas(path):
    with open(empresas_path(path)) as f:
        cfg = json.load(f)['empresas']
    for k, e in cfg.items():
        e['_pastas'] = [re.compile(p) for p in e.get('pastas', [])]
    return cfg

def company_of_prefix(cfg, prefix):
    for k, e in cfg.items():
        if prefix in e.get('prefixos', []):
            return k
    return None

def company_of_dir(cfg, d):
    for k, e in cfg.items():
        if any(p.search(d) for p in e['_pastas']):
            return k
    return None

def id_regex(cfg):
    pref = sorted({p for e in cfg.values() for p in e.get('prefixos', [])}, key=len, reverse=True)
    return re.compile(r'\b(' + '|'.join(map(re.escape, pref)) + r')-(\d{1,6})\b') if pref else None

def find_ids(text, idre, cfg):
    """IDs de task citados (custom id e URL do ClickUp), na ordem de aparição."""
    found = []
    for m in (URL_RE.finditer(text) if text else []):
        v = m.group(1)
        mm = idre.fullmatch(v) if idre else None
        if mm:
            found.append((m.start(), mm.group(1) + '-' + mm.group(2)))
        elif re.search(r'\d', v) and re.search(r'[a-z]', v) and len(v) >= 6:
            found.append((m.start(), CU_MAP.get(v) or 'cu:' + v))  # id bruto do ClickUp, resolvido se mapeado
    if idre:
        for m in idre.finditer(text or ''):
            found.append((m.start(), m.group(1) + '-' + m.group(2)))
    found.sort()
    out = []
    for _, i in found:
        if i not in out:
            out.append(i)
    return out

def find_items(text, itemmap):
    """Itens do quadro do Orca citados ('item 93', 'itens 90, 91 e 95') que a tabela conhecida liga a uma task."""
    out = []
    for m in ITEM_RE.finditer(text or ''):
        for n in re.findall(r'\d+', m.group(1)):
            t = itemmap.get(int(n))
            if t and t not in out:
                out.append(t)
    return out

def task_company(cfg, task):
    if task and '-' in task and not task.startswith('cu:'):
        return company_of_prefix(cfg, task.split('-')[0])
    return None

# ---------------------------------------------------------------- scrub de descrição
SCRUB = [
    (re.compile(r'[a-z][a-z0-9+.-]*://\S+', re.I), ''),
    (re.compile(r'\beyJ[\w-]+\.[\w-]+\.[\w-]+'), '[segredo]'),
    (re.compile(r'\bBearer\s+\S+', re.I), '[segredo]'),
    (re.compile(r'\b(?:github_pat_|gh[ousr]_|AKIA)[A-Za-z0-9_]{12,}'), '[segredo]'),
    (re.compile(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '[e-mail]'),
    (re.compile(r'\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b'), '[doc]'),
    (re.compile(r'\b\d{2}\.?\d{3}\.?\d{3}/?\d{4}-?\d{2}\b'), '[doc]'),
    (re.compile(r'\(?\b\d{2}\)?\s?9?\d{4}[-\s]?\d{4}\b'), '[telefone]'),
    (re.compile(r'\b(?:sk|pk|ghp|gho|xox[bp]|AIza|\$aact)[A-Za-z0-9_\-$.]{12,}'), '[segredo]'),
    (re.compile(r'\b[A-Fa-f0-9]{32,}\b'), '[hash]'),
    (re.compile(r'\b\d{1,3}(?:\.\d{1,3}){3}\b'), '[ip]'),
]

def load_scrub_extra(path):
    """Arquivo JSON {"regex": "substituição"} com nomes de pessoas/clientes a mascarar. Fica fora do repo."""
    if not path:
        return []
    with open(path) as f:
        return [(re.compile(k, re.I), v) for k, v in json.load(f).items()]

def scrub(text, extra):
    t = text or ''
    for rx, rep in extra + SCRUB:
        t = rx.sub(rep, t)
    return re.sub(r'\s+', ' ', t).strip(' :.,;-')

def csv_safe(v):
    """Neutraliza célula que o Excel/Sheets leria como fórmula."""
    return "'" + v if isinstance(v, str) and v[:1] in ('=', '+', '-', '@', '\t', '\r') else v

def md_cell(v):
    return str(v).replace('|', '/').replace('\n', ' ').replace('\r', ' ')

def clean_title(title, extra, limit=150):
    t = TAG_RE.sub('', title.strip().lstrip('#').strip())
    t = re.sub(r'^[A-Z0-9]{2,8}-\d{1,6}:?\s+', '', t)
    t = re.sub(r'\s*\((?:item|itens)\s*\d+[^)]*\)', '', t)
    return scrub(t, extra)[:limit].rstrip()

# ---------------------------------------------------------------- leitura dos históricos
def orca_dir():
    h = os.path.expanduser('~')
    if sys.platform == 'darwin':
        return os.path.join(h, 'Library/Application Support/orca')
    if sys.platform.startswith('win'):
        return os.path.join(os.environ.get('APPDATA') or h, 'orca')
    return os.path.join(os.environ.get('XDG_CONFIG_HOME') or os.path.join(h, '.config'), 'orca')

def roots_default():
    home = os.path.expanduser('~')
    o = orca_dir()
    r = [os.path.join(home, '.claude', 'projects')]
    r += glob.glob(os.path.join(o, 'claude-profiles/*/home/projects'))
    r += glob.glob(os.path.join(o, 'claude-profiles/*/home/.claude/projects'))
    seen, out = set(), []
    for x in r:  # os perfis do Orca costumam ser symlink para ~/.claude/projects: dedupe por realpath
        rp = os.path.realpath(x)
        if os.path.isdir(rp) and rp not in seen:
            seen.add(rp)
            out.append(rp)
    return out

def session_files(roots):
    """sid -> {'dir': pasta, 'main': arquivo|None, 'subs': [arquivos]}; dedupe por (sid, realpath)."""
    res = {}
    for root in roots:
        for d in sorted(os.listdir(root)):
            base = os.path.join(root, d)
            if not os.path.isdir(base):
                continue
            for f in glob.glob(base + '/*.jsonl'):
                s = res.setdefault(os.path.basename(f)[:-6], {'dir': d, 'main': None, 'subs': [], 'seen': set()})
                rp = os.path.realpath(f)
                if rp not in s['seen']:
                    s['seen'].add(rp)
                    s['main'] = f if s['main'] is None else s['main']
            for f in glob.glob(base + '/*/subagents/*.jsonl'):
                sid = os.path.relpath(f, base).split(os.sep)[0]
                s = res.setdefault(sid, {'dir': d, 'main': None, 'subs': [], 'seen': set()})
                rp = os.path.realpath(f)
                if rp not in s['seen']:
                    s['seen'].add(rp)
                    s['subs'].append(f)
    return res

def user_text(e):
    c = (e.get('message') or {}).get('content')
    if isinstance(c, str):
        return c, False
    if isinstance(c, list):
        has_tr = any(isinstance(b, dict) and b.get('type') == 'tool_result' for b in c)
        txt = ''.join(b.get('text', '') for b in c if isinstance(b, dict) and b.get('type') == 'text')
        has_img = any(isinstance(b, dict) and b.get('type') == 'image' for b in c)
        return (txt if txt.strip() or not has_img else '[Image]'), has_tr
    return '', False

def scan_file(path, t0, t1, is_main):
    """Arquivo do Claude Code -> dict(times, atimes, msgs, first). times = atividade na janela (mensagem de sistema/Orca
    não conta); atimes = só atividade do agente; msgs = mensagens de usuário na janela; first = 1ª mensagem do arquivo,
    mesmo antes da janela (a ordem de serviço define o tipo e a task da sessão)."""
    r = dict(times=[], atimes=[], msgs=[], first=None)
    try:
        fh = open(path, errors='replace')
    except OSError:
        return r
    with fh:
        for line in fh:
            if '"timestamp"' not in line or ('"user"' not in line and '"assistant"' not in line):
                continue
            try:
                e = json.loads(line)
                ty = e.get('type')
                t = parse_ts(e['timestamp'])
            except (ValueError, KeyError, TypeError, AttributeError):
                continue
            if ty not in ('user', 'assistant'):
                continue
            txt, has_tr = user_text(e) if ty == 'user' else ('', False)
            typed = ty == 'user' and bool(txt.strip()) and not has_tr
            if typed and is_main and r['first'] is None:
                r['first'] = (t, txt)
            if not (t0 <= t < t1):
                continue
            if typed and is_main:
                r['msgs'].append((t, txt))
            if typed and txt.lstrip().startswith(EXCL_TEMPO):
                continue  # injeção do Orca/sistema não é trabalho
            r['times'].append(t)
            if ty == 'assistant' or has_tr or not is_main:
                r['atimes'].append(t)
    return r

# ---------------------------------------------------------------- outros agentes: Codex, Grok, Gemini (Antigravity)
AGENTES = ('claude', 'codex', 'grok', 'gemini')
# Mensagens "de usuário" do Codex que são injeção de contexto, não digitação.
CODEX_INJECT = ('# AGENTS.md instructions', '<environment_context>', '<user_instructions>', '<turn_aborted>',
                '<permissions instructions>', '<collaboration_mode>')
# Eventos do Grok que provam trabalho (hook_execution, background_tasks, retry_state ficam de fora).
GROK_ATIVOS = {'tool_call', 'tool_call_update', 'agent_thought_chunk', 'agent_message_chunk', 'user_message_chunk', 'turn_completed'}

def enc_dir(cwd):
    """cwd -> nome de pasta no padrão do Claude Code (todo caractere não alfanumérico vira '-'), para casar com empresas.json."""
    return re.sub(r'[^A-Za-z0-9]', '-', cwd or '')

def _roots(cands):
    seen, out = set(), []
    for x in cands:
        rp = os.path.realpath(x)
        if os.path.isdir(rp) and rp not in seen:
            seen.add(rp)
            out.append(rp)
    return out

def roots_codex():
    h = os.path.expanduser('~')
    return _roots([os.path.join(os.environ.get('CODEX_HOME') or os.path.join(h, '.codex'), 'sessions'),
                   os.path.join(orca_dir(), 'codex-runtime-home/home/sessions')])

def roots_grok():
    return _roots([os.path.join(os.path.expanduser('~'), '.grok', 'sessions')])

def roots_gemini():
    """Gemini nesta máquina = Antigravity CLI (agy), cujo histórico fica em ~/.gemini/antigravity-cli/conversations
    e, nos perfis do Orca, em agy-sessions/*/conversations."""
    o = orca_dir()
    return _roots([os.path.join(os.path.expanduser('~'), '.gemini/antigravity-cli/conversations')]
                  + sorted(glob.glob(os.path.join(o, 'agy-sessions/*/conversations')))
                  + [os.path.join(o, 'antigravity-chat/antigravity-cli/conversations')])

def _recent(path, t0):
    try:
        return os.path.getmtime(path) >= t0.timestamp() - 120
    except OSError:
        return False

def _utc_epoch(sec, nanos=0):
    return dt.datetime.fromtimestamp(sec + nanos / 1e9, tz=UTC)

def scan_codex(path, t0, t1):
    """Rollout do Codex: cada linha tem 'timestamp' ISO. Atividade = response_item (menos injeção do sistema) e
    marcos de turno. Devolve (cwd, dict(times, atimes, msgs, first))."""
    cwd, r = None, dict(times=[], atimes=[], msgs=[], first=None)
    try:
        fh = open(path, errors='replace')
    except OSError:
        return cwd, r
    with fh:
        for line in fh:
            if '"type":"response_item"' not in line[:400] and '"type":"event_msg"' not in line[:400] and '"type":"session_meta"' not in line[:400]:
                continue
            try:
                e = json.loads(line)
                t = parse_ts(e['timestamp'])
            except (ValueError, KeyError, TypeError):
                continue
            p = e.get('payload') or {}
            ty, pt = e.get('type'), p.get('type')
            if ty == 'session_meta':
                cwd = p.get('cwd') or cwd
                continue
            user_msg = ty == 'response_item' and pt == 'message' and p.get('role') == 'user'
            txt = ''
            if user_msg:
                txt = ''.join(b.get('text', '') for b in (p.get('content') or []) if isinstance(b, dict))
                if txt.strip() and not txt.lstrip().startswith(CODEX_INJECT):
                    if r['first'] is None:
                        r['first'] = (t, txt)
                else:
                    txt = ''
            if ty == 'event_msg':
                act = pt in ('task_started', 'task_complete', 'turn_aborted')
            else:
                act = pt != 'additional_tools' and not (pt == 'message' and p.get('role') == 'developer')
                if user_msg and not txt:
                    act = False  # injeção de contexto não é atividade
            if not act or not (t0 <= t < t1):
                continue
            r['times'].append(t)
            if user_msg:
                r['msgs'].append((t, txt))
            else:
                r['atimes'].append(t)
    return cwd, r

def scan_grok(sdir, pdir, sid, t0, t1):
    """Sessão do Grok: updates.jsonl (timestamp_us por evento) para atividade; prompt_history.jsonl da pasta do
    projeto (timestamp + session_id + prompt) para o que o usuário digitou. Devolve (cwd, dict(times, atimes, msgs, first))."""
    cwd, r = None, dict(times=[], atimes=[], msgs=[], first=None)
    try:
        with open(os.path.join(sdir, 'summary.json'), errors='replace') as f:
            cwd = ((json.load(f).get('info') or {}).get('cwd'))
    except (OSError, ValueError, AttributeError):
        pass
    try:
        fh = open(os.path.join(sdir, 'updates.jsonl'), errors='replace')
    except OSError:
        return cwd, r
    with fh:
        for line in fh:
            try:
                e = json.loads(line)
                t = _utc_epoch(int(e['timestamp_us']) / 1e6)
                kind = ((e.get('params') or {}).get('update') or {}).get('sessionUpdate')
            except (ValueError, KeyError, TypeError, AttributeError):
                continue
            if kind in GROK_ATIVOS and t0 <= t < t1:
                r['times'].append(t)
                if kind != 'user_message_chunk':
                    r['atimes'].append(t)
    try:
        with open(os.path.join(pdir, 'prompt_history.jsonl'), errors='replace') as f:
            for line in f:
                if sid not in line:
                    continue
                try:
                    e = json.loads(line)
                    t = parse_ts(e['timestamp'])
                except (ValueError, KeyError, TypeError):
                    continue
                if e.get('session_id') == sid and e.get('prompt', '').strip():
                    if r['first'] is None or t < r['first'][0]:
                        r['first'] = (t, e['prompt'])
                    if t0 <= t < t1:
                        r['msgs'].append((t, e['prompt']))
    except OSError:
        pass
    return cwd, r

# Protobuf mínimo (só leitura) para o histórico do Antigravity: cada conversa é um SQLite com a tabela steps;
# steps.metadata (campo 1) é um Timestamp {seconds, nanos}; step_type 14 é a mensagem do usuário.
def _pb_varint(b, i):
    r = s = 0
    while True:
        x = b[i]
        i += 1
        r |= (x & 0x7f) << s
        s += 7
        if not x & 0x80:
            return r, i

def pb_parse(b):
    """[(campo, tipo_wire, valor)] ou None se não for protobuf válido."""
    i, out = 0, []
    try:
        while i < len(b):
            k, i = _pb_varint(b, i)
            f, w = k >> 3, k & 7
            if f == 0:
                return None
            if w == 0:
                v, i = _pb_varint(b, i)
            elif w == 1:
                v, i = b[i:i + 8], i + 8
            elif w == 5:
                v, i = b[i:i + 4], i + 4
            elif w == 2:
                n, i = _pb_varint(b, i)
                if i + n > len(b):
                    return None
                v, i = b[i:i + n], i + n
            else:
                return None
            out.append((f, w, v))
    except IndexError:
        return None
    return out

def pb_strings(b, depth=0):
    """Textos legíveis (UTF-8) em qualquer nível do protobuf."""
    out = []
    for f, w, v in (pb_parse(b) or []):
        if w != 2 or not v:
            continue
        try:
            s = v.decode('utf-8')
            if sum(c.isprintable() or c in '\n\r\t' for c in s) >= 0.98 * len(s):
                out.append(s)
                continue
        except UnicodeDecodeError:
            pass
        if depth < 6:
            out += pb_strings(v, depth + 1)
    return out

def pb_ts(meta):
    """steps.metadata -> datetime UTC (campo 1 = Timestamp) ou None."""
    for f, w, v in (pb_parse(meta) or []):
        if f == 1 and w == 2:
            sub = {a: c for a, _, c in (pb_parse(v) or [])}
            sec = sub.get(1)
            if isinstance(sec, int) and 1.4e9 < sec < 3e9:
                return _utc_epoch(sec, (sub.get(2) or 0) if isinstance(sub.get(2), int) else 0)
    return None

def scan_gemini(path, t0, t1, avisos):
    """Conversa do Antigravity (SQLite, aberta só para leitura). Atividade = todo step com horário; mensagem do
    usuário = step_type 14. Devolve dict(times, atimes, msgs, first)."""
    import sqlite3
    r = dict(times=[], atimes=[], msgs=[], first=None)
    try:
        db = sqlite3.connect(sqlite_ro(path), uri=True)
        rows = db.execute('select step_type, metadata, step_payload from steps order by idx').fetchall()
        db.close()
    except sqlite3.Error as ex:
        avisos.append('histórico do Gemini ilegível (%s): %s' % (os.path.basename(path), ex))
        return r
    for st, meta, payload in rows:
        t = pb_ts(meta) if meta else None
        if not t:
            continue
        txt = ''
        if st == 14 and payload:
            txt = '\n'.join(pb_strings(payload))
            i = txt.find('You are working inside Orca')
            if i > 0:
                txt = txt[i:]
            if txt.strip() and r['first'] is None:
                r['first'] = (t, txt)
        if not (t0 <= t < t1):
            continue
        r['times'].append(t)
        if txt.strip():
            r['msgs'].append((t, txt))
        elif st != 14:
            r['atimes'].append(t)
    return r

def sqlite_ro(path):
    return 'file:%s?mode=ro' % urllib.parse.quote(os.path.abspath(path))

def gemini_workspaces(root):
    """conversation_id -> cwd, pelo conversation_summaries.db ao lado da pasta conversations/."""
    import sqlite3
    out = {}
    p = os.path.join(os.path.dirname(root), 'conversation_summaries.db')
    if not os.path.exists(p):
        return out
    try:
        db = sqlite3.connect(sqlite_ro(p), uri=True)
        for cid, ws in db.execute('select conversation_id, workspace_uris from conversation_summaries'):
            try:
                uri = (json.loads(ws) or [''])[0]
            except ValueError:
                continue
            if uri.startswith('file://'):
                out[cid] = urllib.parse.unquote(urllib.parse.urlparse(uri).path)
        db.close()
    except sqlite3.Error:
        pass
    return out

def load_other_agents(roots, t0, t1, avisos):
    """roots: {'codex': [...], 'grok': [...], 'gemini': [...]}. Devolve sessões brutas
    [{agent, sid, dir, times, msgs}], deduplicadas por (agente, id da sessão)."""
    raw, seen = [], set()
    def add(agent, sid, cwd, r):
        if r['times'] and (agent, sid) not in seen:
            seen.add((agent, sid))
            raw.append(dict(agent=agent, sid=sid, dir=enc_dir(cwd), **r))
    for root in roots.get('codex', []):
        for f in sorted(glob.glob(os.path.join(root, '**', 'rollout-*.jsonl'), recursive=True)):
            if not _recent(f, t0):
                continue
            m = re.search(r'([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\.jsonl$', f)
            cwd, r = scan_codex(f, t0, t1)
            add('codex', m.group(1) if m else os.path.basename(f)[:-6], cwd, r)
    for root in roots.get('grok', []):
        for pdir in sorted(glob.glob(os.path.join(root, '*'))):
            if not os.path.isdir(pdir):
                continue
            for sdir in sorted(glob.glob(os.path.join(pdir, '*', 'updates.jsonl'))):
                sdir = os.path.dirname(sdir)
                if not _recent(os.path.join(sdir, 'updates.jsonl'), t0):
                    continue
                sid = os.path.basename(sdir)
                cwd, r = scan_grok(sdir, pdir, sid, t0, t1)
                add('grok', sid, cwd or urllib.parse.unquote(os.path.basename(pdir)), r)
    for root in roots.get('gemini', []):
        ws = gemini_workspaces(root)
        for f in sorted(glob.glob(os.path.join(root, '*.db'))):
            if not _recent(f, t0) and not _recent(f + '-wal', t0):
                continue
            sid = os.path.basename(f)[:-3]
            add('gemini', sid, ws.get(sid), scan_gemini(f, t0, t1, avisos))
    return raw

def sid_matches(s, key):
    """key: 'claude:ab12cd34', 'codex:...', ou id puro (início ou fim do UUID, 8+ hex). Id puro vale para qualquer agente."""
    agent, _, rest = key.partition(':') if key.partition(':')[0] in AGENTES else ('', '', key)
    flat = s['sid'].replace('-', '')
    k = rest.replace('-', '')
    return bool(k) and (not agent or agent == s['agent']) and (flat.startswith(k) or flat.endswith(k))

def short_id(agent, sid):
    """claude: 8 primeiros (compatível com o que já existe); os demais usam UUIDv7, cujo início é só relógio: 8 últimos."""
    flat = sid.replace('-', '')
    return agent + ':' + (flat[:8] if agent == 'claude' else flat[-8:])

def agentes_of(ids):
    return '+'.join(sorted({i.split(':')[0] for i in ids if ':' in i}))

def owner_kind(txt):
    s = txt.strip()
    if s.startswith(EXCL):
        return None
    if s.startswith('[Image') or re.fullmatch(r'(\[Image #\d+\]\s*)+', s):
        return 'img'
    return 'text'

def parse_order(first):
    i = first.find('=== TASK ===')
    body = first[i + 12:].strip() if i >= 0 else first.strip()
    return body.split('\n', 1)[0].strip(), body

def load_sessions(cfg, files, t0, t1, idre, extra, others=()):
    raw = []
    for sid, f in files.items():
        acc = dict(times=[], atimes=[], msgs=[], first=None)
        for p in ([f['main']] if f['main'] else []) + f['subs']:
            if not _recent(p, t0):
                continue
            r = scan_file(p, t0, t1, p == f['main'])
            for k in ('times', 'atimes', 'msgs'):
                acc[k] += r[k]
            acc['first'] = acc['first'] or r['first']
        if acc['times']:
            raw.append(dict(agent='claude', sid=sid, dir=f['dir'], **acc))
    raw += list(others)
    out = []
    for r in raw:
        times, msgs, d = r['times'], sorted(r['msgs']), r['dir']
        head = r.get('first') or (msgs[0] if msgs else None)
        first = head[1] if head else ''
        rest = msgs[1:] if msgs and head == msgs[0] else msgs  # mensagens depois da ordem de serviço
        fs = first.lstrip()
        bot = re.search(r'-orca-bots-([a-z-]+)$', d)
        if fs.startswith('You are working inside Orca'):
            kind = 'worker'
        elif fs.startswith(UTIL):
            kind = 'utilitario'
        else:
            owner = [m for m in msgs if owner_kind(m[1])]
            if bot and owner:
                kind = 'chat-dono'
            elif bot:
                kind = 'ronda'
            elif fs.startswith('<local-command-caveat>') or owner:
                kind = 'direto-dono'
            else:
                kind = 'outro'
        s = dict(sid=r['sid'], agent=r['agent'], id=short_id(r['agent'], r['sid']), dir=d, kind=kind, times=sorted(times),
                 atimes=r.get('atimes', []), msgs=msgs, rest=rest, bot=bot[1] if bot else None, company_dir=company_of_dir(cfg, d))
        if kind == 'worker':
            title, body = parse_order(first)
            s['title_raw'], s['body'] = title, body
        out.append(s)
    return out

# ---------------------------------------------------------------- ligação sessão -> task / empresa
def load_mapa(paths):
    """CSVs com colunas id_sessao (ou id; claude:xxxxxxxx ou prefixo), item, task, descricao (extras ignoradas).
    Vários arquivos: o primeiro que cita a sessão vale. Linhas sem task de verdade (vazia, 'sem task...') só
    marcam a sessão como sem task quando vêm de arquivo com a coluna id_sessao."""
    m, items = {}, {}
    for path in (paths or []):
        with open(path, encoding='utf-8') as fh:
            rows = list(csv.DictReader(fh))
        for r in rows:
            sid = (r.get('id_sessao') or r.get('id') or '').strip()
            sid = sid[7:] if sid.startswith('claude:') else sid  # claude: é o prefixo legado; os outros agentes mantêm o prefixo
            task = (r.get('task') or '').strip()
            if not re.fullmatch(r'[A-Z0-9]+-\d+', task):
                task = None
            if r.get('tipo') not in (None, '', 'worker'):
                continue
            if sid and sid not in m and (task or 'id_sessao' in r):
                m[sid] = dict(task=task, item=(r.get('item') or '').strip(), desc=(r.get('descricao') or '').strip())
            if task and (r.get('item') or '').strip().isdigit():
                items.setdefault(int(r['item']), task)
    return m, items

def mapa_get(mapa, s):
    for k, v in mapa.items():
        if sid_matches(s, k if k.partition(':')[0] in AGENTES else 'claude:' + k):
            return v
    return None

def resolve_worker(s, cfg, idre, mapa, itemmap):
    mp = mapa_get(mapa, s)
    if mp:
        if mp['task']:
            return mp['task'], 'mapa fornecido', [], mp['desc']
        return None, 'mapa fornecido: sessão marcada sem task', [], mp['desc']
    ids_t = find_ids(s['title_raw'], idre, cfg)
    if ids_t:
        return ids_t[0], 'ID no título da ordem', ids_t[1:], ''
    ti = find_items(s['title_raw'], itemmap)
    if ti:
        return ti[0], 'item do título ligado à task pela tabela de itens', ti[1:], ''
    # corpo da ordem e conversa: ID único ou dominante
    cnt = Counter()
    for t, txt in [(None, s['body'][:6000])] + [(t, x[:6000]) for t, x in s['rest']]:
        if txt.startswith(('[Orca', '<system-reminder>')):
            continue
        for i in find_ids(txt, idre, cfg):
            cnt[i] += 1
    bi = find_items(s['body'][:2500], itemmap)
    if bi and not cnt:
        return bi[0], 'item citado no corpo da ordem, ligado à task pela tabela de itens', bi[1:], ''
    if len(cnt) == 1:
        return next(iter(cnt)), 'único ID citado na ordem/conversa', [], ''
    if cnt:
        (top, c), = cnt.most_common(1)
        tot = sum(cnt.values())
        if c >= 2 and c / tot >= 0.6:
            return top, 'ID dominante na ordem/conversa (%d de %d citações)' % (c, tot), [k for k in cnt if k != top], ''
        return None, 'IDs citados sem predominância', [k for k, _ in cnt.most_common(4)], ''
    return None, 'nenhum ID de task na ordem nem na conversa', [], ''

def chat_label(msgs, a, b, cfg, idre, default_company, itemmap):
    """Task e empresa de um intervalo de chat pelo que o dono e os workers citam dentro dele."""
    cnt, kw = Counter(), Counter()
    lead = dt.timedelta(seconds=120)  # a mensagem que dispara o trabalho (injeção do Orca) chega pouco antes do 1º evento do agente
    for t, txt in msgs:
        if not (a - lead <= t <= b) or txt.startswith(('[Orca', '<system-reminder>')):
            continue
        for i in find_ids(txt[:4000], idre, cfg) + find_items(txt[:4000], itemmap):
            cnt[i] += 1
        low = txt[:4000].lower()
        for k, e in cfg.items():
            for w in e.get('palavras', []):
                if w in low:
                    kw[k] += 1
    task, why = None, 'sem ID de task no intervalo'
    if cnt:
        (top, c), = cnt.most_common(1)
        tot = sum(cnt.values())
        if len(cnt) == 1 or (c >= 2 and c / tot >= 0.6):
            task, why = top, 'ID citado no intervalo (%d de %d)' % (c, tot)
        else:
            why = 'IDs dispersos no intervalo: ' + ', '.join('%s:%d' % x for x in cnt.most_common(3))
    comp = task_company(cfg, task) if task else None
    if not comp and cnt:
        cs = Counter(task_company(cfg, i) for i in cnt if task_company(cfg, i))
        if len(cs) == 1:
            comp = next(iter(cs))
    if not comp:
        comp = default_company
    crit = None
    if not comp and kw:
        top = kw.most_common(2)
        if len(top) == 1 or top[0][1] > top[1][1]:
            comp, crit = top[0][0], 'empresa por palavra-chave'
    return task, comp, why, crit, sorted(cnt)

# ---------------------------------------------------------------- recorte de sobreposição
def split_overlaps(items):
    """items: [{task, sid, title, start, end}] da MESMA empresa. Janela comum (2+ tasks ativas, contígua) é
    dividida em intervalos consecutivos, um por task, cada task com a soma das suas frações de tempo na
    janela (d/k em cada trecho com k tasks ativas), na ordem em que entraram. A mesma task simultânea em
    duas sessões conta uma vez. Trecho com uma task só fica com ela. Pedaços contíguos da mesma task se fundem.
    Devolve [{task, start, end, srcs, titles}]."""
    if not items:
        return []
    bounds = sorted({i['start'] for i in items} | {i['end'] for i in items})
    segs = []
    for a, b in zip(bounds, bounds[1:]):
        act = [i for i in items if i['start'] <= a and i['end'] >= b]
        if act:
            tasks = []
            for i in sorted(act, key=lambda x: (x['start'], x['task'])):
                if i['task'] not in tasks:
                    tasks.append(i['task'])
            segs.append((a, b, tasks, act))

    def src(task, act):
        m = [i for i in act if i['task'] == task]
        return [i['sid'] for i in m], [i['title'] for i in m]

    pieces, k = [], 0
    while k < len(segs):
        a, b, tasks, act = segs[k]
        if len(tasks) == 1:
            ss, tt = src(tasks[0], act)
            pieces.append(dict(task=tasks[0], start=a, end=b, srcs=ss, titles=tt))
            k += 1
            continue
        j = k  # região: trechos contíguos com 2+ tasks ativas
        while j + 1 < len(segs) and len(segs[j + 1][2]) > 1 and segs[j + 1][0] == segs[j][1]:
            j += 1
        region = segs[k:j + 1]
        alloc, order, ss, tt = {}, [], defaultdict(list), defaultdict(list)
        for ra, rb, rt, ract in region:
            for t in rt:
                alloc[t] = alloc.get(t, dt.timedelta()) + (rb - ra) / len(rt)
                if t not in order:
                    order.append(t)
                x, y = src(t, ract)
                ss[t] = sorted(set(ss[t]) | set(x))
                tt[t] = list(dict.fromkeys(tt[t] + y))
        cur = region[0][0]
        for n, t in enumerate(order):
            end = region[-1][1] if n == len(order) - 1 else cur + alloc[t]
            pieces.append(dict(task=t, start=cur, end=end, srcs=ss[t], titles=tt[t]))
            cur = end
        k = j + 1
    pieces.sort(key=lambda p: (p['task'], p['start']))
    merged = []
    for p in pieces:
        q = merged[-1] if merged else None
        if q and q['task'] == p['task'] and q['end'] == p['start']:
            q['end'] = p['end']
            q['srcs'] = sorted(set(q['srcs']) | set(p['srcs']))
            q['titles'] = list(dict.fromkeys(q['titles'] + p['titles']))
        else:
            merged.append(p)
    merged.sort(key=lambda p: (p['start'], p['task']))
    return merged

def union(ranges):
    out = []
    for a, b in sorted(ranges):
        if out and a <= out[-1][1]:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b])
    return [tuple(x) for x in out]

def subtract(a, b, cover):
    """[a,b) menos a união 'cover' (lista ordenada de (x,y)). Devolve lista de (inicio, fim)."""
    res, cur = [], a
    for x, y in cover:
        if y <= cur or x >= b:
            continue
        if x > cur:
            res.append((cur, x))
        cur = max(cur, y)
        if cur >= b:
            break
    if cur < b:
        res.append((cur, b))
    return res

def overlap_len(a, b, cover):
    return sum((min(b, y) - max(a, x)).total_seconds() for x, y in cover if min(b, y) > max(a, x)) / 60.0

# ---------------------------------------------------------------- lançamentos existentes
def _first(d, *keys):
    for k in keys:
        if isinstance(d, dict) and d.get(k) not in (None, ''):
            return d[k]
    return None

def to_dt(v):
    """epoch (s ou ms) ou ISO -> datetime; valor ilegível -> None (o registro vira aviso, não derruba a execução)."""
    if v is None:
        return None
    try:
        if isinstance(v, (int, float)) or (isinstance(v, str) and re.fullmatch(r'\d{10,13}', v)):
            n = float(v)
            return dt.datetime.fromtimestamp(n / 1000.0 if n > 1e11 else n, tz=UTC)
        return parse_arg_time(str(v)) if not str(v).endswith('Z') else parse_ts(str(v))
    except (ValueError, TypeError, OverflowError, OSError):
        return None

def load_existing(path, cfg, idre):
    """JSON exportado pelo agente (get_time_entries). Aceita lista, ou {data|time_entries|entries: [...]}.
    Campos aceitos: task/task_id/custom_id (ou task.custom_id/id), start/inicio, end/fim, duration/duracao
    (sempre milissegundos, a unidade da API do ClickUp; sem heurística)."""
    if not path:
        return [], []
    with open(path) as f:
        raw = json.load(f)
    if isinstance(raw, dict):
        raw = _first(raw, 'data', 'time_entries', 'entries', 'lancamentos') or []
    out, avisos = [], []
    for n, r in enumerate(raw):
        t = _first(r, 'task', 'task_id', 'custom_id', 'task_custom_id')
        if isinstance(t, dict):
            t = _first(t, 'custom_id', 'id')
        a = to_dt(_first(r, 'start', 'inicio', 'início'))
        b = to_dt(_first(r, 'end', 'fim'))
        d = _first(r, 'duration', 'duracao', 'duração')
        if a and not b and d is not None:
            try:
                b = a + dt.timedelta(milliseconds=float(d))
            except (ValueError, TypeError, OverflowError):
                b = None
        if not a or not b or b <= a:
            avisos.append('lançamento #%d ignorado: sem início/fim utilizável' % n)
            continue
        emp = _first(r, 'empresa')
        if t:
            t = CU_MAP.get(str(t), t)  # ID bruto -> custom id, quando mapeado em --ids-clickup
        if not emp and t:
            ids = find_ids(str(t), idre, cfg)
            emp = task_company(cfg, ids[0]) if ids else None
        out.append(dict(task=str(t) if t else None, start=a, end=b, empresa=emp,
                        user=_first(r, 'user', 'usuario', 'autor')))
        if not emp:
            avisos.append('lançamento #%d (task %s) sem empresa identificável: tratado como de TODAS as empresas (conservador)' % (n, t))
    return out, avisos

# ---------------------------------------------------------------- pipeline
def build(args):
    cfg = load_empresas(args.empresas)
    if args.ids_clickup:
        with open(args.ids_clickup) as f:
            CU_MAP.update(json.load(f))
    idre = id_regex(cfg)
    extra = load_scrub_extra(args.scrub)
    t0, t1 = parse_arg_time(args.inicio), parse_arg_time(args.fim)
    gap = args.corte_min * 60
    mapa, itemmap = load_mapa(args.mapa)
    want = set((args.agentes or ','.join(AGENTES)).replace(' ', '').split(','))
    if want - set(AGENTES):
        sys.exit('--agentes aceita: ' + ','.join(AGENTES))
    given = dict(claude=args.raiz, codex=args.raiz_codex, grok=args.raiz_grok, gemini=args.raiz_gemini)
    if any(given.values()):  # raiz explícita: só o que foi passado (não mistura com o histórico real da máquina)
        roots = {k: _roots(v or []) for k, v in given.items()}
    else:
        roots = dict(claude=roots_default(), codex=roots_codex(), grok=roots_grok(), gemini=roots_gemini())
    roots = {k: (v if k in want else []) for k, v in roots.items()}
    files = session_files(roots['claude'])
    avisos = []
    others = load_other_agents(roots, t0.astimezone(UTC), t1.astimezone(UTC), avisos)
    sessions = load_sessions(cfg, files, t0.astimezone(UTC), t1.astimezone(UTC), idre, extra, others)
    only = set(x.strip() for x in (args.sessoes or '').split(',') if x.strip())
    pick = {s['id'] for s in sessions if any(sid_matches(s, o) for o in only)} if only else None  # filtra só a saída
    if only and not pick:
        sys.exit('--sessoes: nenhuma sessão encontrada na janela para ' + ','.join(sorted(only)))
    if want != set(AGENTES):
        avisos.append('--agentes parcial (%s): a sobreposição com os demais agentes da mesma empresa NÃO foi verificada' % ','.join(sorted(want)))
    existing, avisos0 = load_existing(args.lancamentos, cfg, idre)
    avisos += avisos0
    existing_dono, avisos2 = load_existing(args.lancamentos_dono, cfg, idre)
    avisos += avisos2

    srows, items, pend, owner_msgs, ignored = [], [], [], [], []
    task_title = {}
    for s in sorted(sessions, key=lambda x: x['times'][0]):
        k = s['kind']
        blocks = to_blocks(s['times'], gap)
        row = dict(id=s['id'], agente=s['agent'], tipo=k, pasta=s['dir'], empresa=s['company_dir'] or '', task='', criterio='',
                   inicio=fmt(blocks[0][0]), fim=fmt(blocks[-1][1]),
                   minutos=round(sum(dur_min(a, b) for a, b, _ in blocks), 1), intervalos=len(blocks), contada='sim', motivo='')
        if k == 'utilitario':
            row.update(contada='não', motivo='sessão utilitária do Orca (nome de chat/branch)')
            srows.append(row)
            continue
        if k == 'worker':
            task, crit, cands, desc = resolve_worker(s, cfg, idre, mapa, itemmap)
            comp = task_company(cfg, task) or s['company_dir']
            title = scrub(desc, extra) if desc else clean_title(s['title_raw'], extra)
            row.update(task=task or '', criterio=crit, empresa=comp or '')
            if task and title and task not in task_title:
                task_title[task] = title
            if task and task.startswith('cu:'):  # ID bruto sem mapeamento: nunca vai direto para lançamento
                crit, cands, task = 'ID bruto do ClickUp sem mapeamento em --ids-clickup', [task], None
            for a, b, n in blocks:
                it = dict(sid=s['id'], tipo=k, company=comp, task=task, start=a, end=b, title=title, crit=crit, cands=cands)
                (items if task else pend).append(it)
        else:
            default = s['company_dir'] if s['bot'] and s['company_dir'] else None
            if not s['bot']:
                default = s['company_dir']
            for a, b, n in blocks:
                if not any(a <= t <= b for t in s['atimes']):
                    continue  # sem nenhum evento do agente no bloco: é digitação do dono, não execução de agente
                if k == 'ronda':
                    task, comp, why, crit2, cands = None, default, 'ronda automática do bot: sem task por natureza', None, []
                else:
                    task, comp, why, crit2, cands = chat_label(s['msgs'], a, b, cfg, idre, default, itemmap)
                    if task and task.startswith('cu:'):
                        task, why, cands = None, 'ID bruto do ClickUp sem mapeamento em --ids-clickup', [task]
                title = ''
                if not task:
                    own = [x for t, x in s['msgs'] if a <= t <= b and owner_kind(x) == 'text']
                    title = clean_title(own[0].split('\n', 1)[0], extra, 100) if own else ''
                it = dict(sid=s['id'], tipo=k, company=comp, task=task, start=a, end=b, title=title,
                          crit=why + (' / ' + crit2 if crit2 else ''), cands=cands, bot=s['bot'])
                (items if task else pend).append(it)
            if k in ('chat-dono', 'direto-dono'):
                for t, x in s['msgs']:
                    kk = owner_kind(x)
                    if kk and (not pick or s['id'] in pick):
                        owner_msgs.append(dict(t=t, sid=s['id'], bot=s['bot'], kind=kk, company_dir=s['company_dir'], text=x[:4000]))
        srows.append(row)

    # descrição dos intervalos de chat com task: título conhecido da task ou texto genérico
    for it in items:
        if not it['title']:
            it['title'] = task_title.get(it['task'], 'Atendimento no chat do bot' + (' ' + it['bot'] if it.get('bot') else ''))

    only_c = args.empresa
    companies = sorted({i['company'] for i in items + pend if i['company']} - ({None} if only_c else set()))
    if only_c:
        companies = [only_c]
    proposal, residue, already, pend_out = [], [], [], []
    ex_by_c = lambda c: union([(e['start'], e['end']) for e in existing if e['empresa'] in (c, None)])
    for c in companies:
        its = [i for i in items if i['company'] == c]
        pieces = split_overlaps(its)
        covered = ex_by_c(c)
        for p in pieces:
            if pick and not set(p['srcs']) & pick:
                continue  # recorte feito com todas as sessões; só a saída é filtrada
            frags = subtract(p['start'], p['end'], covered)
            dup = dur_min(p['start'], p['end']) - sum(dur_min(a, b) for a, b in frags)
            if dup > 0.05:
                already.append(dict(empresa=c, task=p['task'], minutos=round(dup, 1), inicio=iso(p['start']), fim=iso(p['end'])))
            for a, b in frags:
                row = dict(empresa=c, task=p['task'], inicio=a, fim=b, segundos=int((b - a).total_seconds()),
                           descricao=p['titles'][0] if len(p['titles']) == 1 else '; '.join(p['titles'][:2]),
                           sessoes=p['srcs'])
                (proposal if row['segundos'] >= args.minimo_seg else residue).append(row)
        cover_task = union([(p['start'], p['end']) for p in pieces] + covered)
        for it in pend:
            if it['company'] != c or (pick and it['sid'] not in pick):
                continue
            net = overlap_len(it['start'], it['end'], cover_task)
            total = dur_min(it['start'], it['end'])
            pend_out.append(dict(empresa=c, sessao=it['sid'], tipo=it['tipo'], inicio=it['start'], fim=it['end'],
                                 minutos=round(total, 1), minutos_sem_cobertura=round(total - net, 1),
                                 motivo=it['crit'], candidatas=it['cands'], dica=it['title']))
    sem_empresa = [it for it in pend + items if not it['company'] and (not pick or it['sid'] in pick)] if not only_c else []

    # tempo do dono: por empresa, mensagens agrupadas com o mesmo corte, entre todas as sessões
    owner_blocks = owner_time(owner_msgs, cfg, idre, gap, only_c)
    owner_blocks_net = []
    for ob in owner_blocks:
        cov = union([(e['start'], e['end']) for e in existing_dono if e['empresa'] in (ob['empresa'], None)])
        if ob['fim'] > ob['inicio']:
            for a, b in subtract(ob['inicio'], ob['fim'], cov):
                owner_blocks_net.append(dict(ob, inicio=a, fim=b, minutos=round(dur_min(a, b), 1)))
        elif not any(x <= ob['inicio'] <= y for x, y in cov):
            owner_blocks_net.append(ob)
    cov_ag = {c: ex_by_c(c) for c in {o['empresa'] for o in owner_blocks_net if o['empresa']}}
    for o in owner_blocks_net:
        cv = cov_ag.get(o['empresa'], [])
        o['coberto_min'] = round(overlap_len(o['inicio'], o['fim'], cv), 1) if o['fim'] > o['inicio'] else 0.0
    return dict(cfg=cfg, params=dict(inicio=iso(t0), fim=iso(t1), corte_min=args.corte_min, minimo_seg=args.minimo_seg,
                                      empresa=only_c, raizes={k: v for k, v in roots.items() if v}, lancamentos_existentes=len(existing)),
                sessions=[r for r in srows if not pick or r['id'] in pick], proposal=proposal, residue=residue, already=already, pending=pend_out,
                sem_empresa=sem_empresa, owner=owner_blocks_net, avisos=avisos, itens_total=len(items))

def owner_time(msgs, cfg, idre, gap, only_c):
    """Blocos de tempo do dono: mensagens digitadas, mesma empresa, pausa ≤ corte. Bloco de 1 mensagem tem
    duração 0 medida: vai marcado como dúvida (convenção de 2 min fica fora do total medido)."""
    # empresa por mensagem: citação de task, bot, pasta; senão palavra-chave; senão sem empresa
    lab = []
    for m in msgs:
        ids = find_ids(m['text'][:4000], idre, cfg)
        comp = next((task_company(cfg, i) for i in ids if task_company(cfg, i)), None)
        why = 'task citada' if comp else ''
        if not comp and m['bot']:
            comp = company_of_bot(cfg, m['bot'])
            why = 'bot' if comp else ''
        if not comp and m['company_dir']:
            comp, why = m['company_dir'], 'pasta'
        if not comp:
            low = m['text'][:4000].lower()
            kw = Counter({k: sum(1 for w in e.get('palavras', []) if w in low) for k, e in cfg.items()})
            top = kw.most_common(1)[0]
            if top[1]:
                comp, why = top[0], 'palavra-chave'
        lab.append(dict(m, empresa=comp, por=why))
    out = []
    for c in sorted({x['empresa'] for x in lab}, key=lambda z: (z is None, z or '')):
        if only_c and c not in (only_c, None):
            continue
        ms = sorted((x for x in lab if x['empresa'] == c), key=lambda x: x['t'])
        cur = None
        for x in ms:
            if cur and (x['t'] - cur['fim']).total_seconds() <= gap:
                cur['fim'] = x['t']; cur['mensagens'] += 1; cur['sessoes'].add(x['sid']); cur['por'].add(x['por'] or 'sem sinal')
            else:
                if cur: out.append(cur)
                cur = dict(empresa=c, inicio=x['t'], fim=x['t'], mensagens=1, sessoes={x['sid']}, por={x['por'] or 'sem sinal'})
        if cur: out.append(cur)
    for o in out:
        o['sessoes'] = sorted(o['sessoes']); o['por'] = sorted(o['por'])
        o['minutos'] = round(dur_min(o['inicio'], o['fim']), 1)
        d = []
        if o['empresa'] is None:
            d.append('empresa não identificada (chat multiempresa ou terminal): o dono diz a qual empresa pertence')
        elif 'palavra-chave' in o['por']:
            d.append('empresa inferida por palavra-chave')
        if o['mensagens'] == 1:
            d.append('mensagem isolada: duração real não medível (a convenção de 2 min fica a critério do dono)')
        o['duvida'] = '; '.join(d)
    return out

def company_of_bot(cfg, bot):
    for k, e in cfg.items():
        if bot in e.get('bots', []):
            return k
    return None

# ---------------------------------------------------------------- saída
def day_split(a, b):
    """Parte [a,b) por dia de America/Sao_Paulo -> {YYYY-MM-DD: minutos}."""
    out, cur = {}, a
    while cur < b:
        nxt = (loc(cur).replace(hour=0, minute=0, second=0, microsecond=0) + dt.timedelta(days=1)).astimezone(UTC)
        e = min(b, nxt)
        d = loc(cur).strftime('%Y-%m-%d')
        out[d] = out.get(d, 0) + dur_min(cur, e)
        cur = e
    return out

def hm(m):
    return '%dh%02d' % divmod(int(round(m)), 60) if m >= 60 else '%d min' % round(m)

def write_outputs(R, outdir, extra_note=''):
    os.makedirs(outdir, exist_ok=True)
    pr, ow = R['proposal'], R['owner']
    js = dict(
        parametros=R['params'],
        regra='tempo medido; corte de inatividade de %d min; sem sobreposição dentro da mesma empresa; nada é lançado por este script' % R['params']['corte_min'],
        lancamentos=[dict(empresa=p['empresa'], task=p['task'], agente=agentes_of(p['sessoes']), inicio=iso(p['inicio']), fim=iso(p['fim']),
                          inicio_ms=int(p['inicio'].timestamp() * 1000), duracao_ms=int(p['segundos'] * 1000),
                          duracao_min=round(p['segundos'] / 60, 1), descricao=p['descricao'], sessoes=p['sessoes']) for p in pr],
        tempo_dono=[dict(empresa=o['empresa'], agente=agentes_of(o['sessoes']), inicio=iso(o['inicio']), fim=iso(o['fim']), minutos=o['minutos'], coberto_por_lancamento_existente_min=o.get('coberto_min', 0),
                         mensagens=o['mensagens'], duvida=o['duvida'], sessoes=o['sessoes']) for o in ow],
        pendencias=[dict(p, agente=agentes_of([p['sessao']]), inicio=iso(p['inicio']), fim=iso(p['fim'])) for p in R['pending']],
        ja_lancado_removido=R['already'],
        abaixo_do_minimo=[dict(empresa=p['empresa'], task=p['task'], inicio=iso(p['inicio']), fim=iso(p['fim']), segundos=p['segundos']) for p in R['residue']],
        sem_empresa=[dict(sessao=i['sid'], inicio=iso(i['start']), fim=iso(i['end']), minutos=round(dur_min(i['start'], i['end']), 1), task=i['task']) for i in R['sem_empresa']],
        avisos=R['avisos'])
    with open(os.path.join(outdir, 'proposta-lancamentos.json'), 'w') as f:
        json.dump(js, f, ensure_ascii=False, indent=1)
    with open(os.path.join(outdir, 'sessoes.csv'), 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(R['sessions'][0].keys()) if R['sessions'] else ['id'])
        w.writeheader(); w.writerows({k: csv_safe(v) for k, v in r.items()} for r in R['sessions'])
    with open(os.path.join(outdir, 'pendencias.csv'), 'w', newline='') as f:
        w = csv.writer(f)
        w.writerow(['empresa', 'agente', 'sessao', 'tipo', 'inicio', 'fim', 'minutos', 'minutos_sem_cobertura_de_task', 'motivo', 'candidatas', 'dica'])
        for p in R['pending']:
            w.writerow([csv_safe(v) for v in (p['empresa'], agentes_of([p['sessao']]), p['sessao'], p['tipo'], fmt(p['inicio']), fmt(p['fim']), p['minutos'], p['minutos_sem_cobertura'], p['motivo'], ' '.join(p['candidatas']), p['dica'])])
    with open(os.path.join(outdir, 'tempo-dono.csv'), 'w', newline='') as f:
        w = csv.writer(f)
        w.writerow(['dia', 'empresa', 'agente', 'inicio', 'fim', 'minutos_medidos', 'mensagens', 'duvida'])
        for o in ow:
            w.writerow([loc(o['inicio']).strftime('%Y-%m-%d'), o['empresa'] or '', agentes_of(o['sessoes']), fmt(o['inicio']), fmt(o['fim']), o['minutos'], o['mensagens'], csv_safe(o['duvida'])])
    with open(os.path.join(outdir, 'proposta-lancamentos.csv'), 'w', newline='') as f:
        w = csv.writer(f)
        w.writerow(['empresa', 'task', 'agente', 'inicio_brasilia', 'fim_brasilia', 'minutos', 'descricao', 'sessoes'])
        for p in pr:
            w.writerow([p['empresa'], p['task'], agentes_of(p['sessoes']), fmt(p['inicio']), fmt(p['fim']), round(p['segundos'] / 60, 1), csv_safe(p['descricao']), ' '.join(p['sessoes'])])
    with open(os.path.join(outdir, 'proposta-lancamentos.md'), 'w') as f:
        f.write(render_md(R, extra_note))
    return js

def render_md(R, extra_note=''):
    P = R['params']
    L = ['# Proposta de lançamentos de horas dos agentes (Claude Code, Codex, Grok, Gemini)',
         '',
         'Janela: %s a %s (America/Sao_Paulo). Corte de inatividade: %d min. Empresa: %s. **Proposta: nada foi lançado no ClickUp.**' %
         (P['inicio'][:16].replace('T', ' '), P['fim'][:16].replace('T', ' '), P['corte_min'], P['empresa'] or 'todas'), '']
    if extra_note:
        L += [extra_note, '']
    by_task, by_day = defaultdict(float), defaultdict(float)
    for p in R['proposal']:
        by_task[p['task']] += p['segundos'] / 60
        for d, m in day_split(p['inicio'], p['fim']).items():
            by_day[d] += m
    tot = sum(by_task.values())
    L += ['## 1. Totais', '',
          '| Item | Horas | Observação |', '|---|---|---|',
          '| Execução dos agentes, sem sobreposição, com task | **%.2f h** | %d lançamentos em %d tasks |' % (tot / 60, len(R['proposal']), len(by_task))]
    pend_net = sum(p['minutos_sem_cobertura'] for p in R['pending'])
    L.append('| Pendências (sessões sem task), já descontada a cobertura de tasks | %.2f h | não lançar às cegas; ver seção 5 |' % (pend_net / 60))
    mine = lambda o: o['empresa'] == P['empresa'] or not P['empresa']
    ow_t = sum(o['minutos'] for o in R['owner'] if mine(o))
    ow_iso = sum(1 for o in R['owner'] if o['mensagens'] == 1 and mine(o))
    L.append('| Gestão do dono nos chats (medida, linha separada) | **%.2f h** | %d blocos; %d mensagens isoladas sem duração medível (seção 4) |' % (ow_t / 60, sum(1 for o in R['owner'] if mine(o)), ow_iso))
    ow_cov = sum(o.get('coberto_min', 0) for o in R['owner'] if mine(o))
    if R['params']['lancamentos_existentes']:
        L.append('| (informativo) parte da gestão do dono que cai em intervalo já lançado no ClickUp | %.2f h | os lançamentos existentes não distinguem agente de dono; o dono decide se a gestão é cobrada à parte |' % (ow_cov / 60))
    ow_none = [o for o in R['owner'] if o['empresa'] is None and P['empresa']]
    if ow_none:
        L.append('| Gestão do dono sem empresa definida (dúvida, fora do total acima) | %.2f h | %d blocos; o dono diz a que empresa pertencem |' % (sum(o['minutos'] for o in ow_none) / 60, len(ow_none)))
    if R['already']:
        L.append('| Já lançado no ClickUp (removido da proposta) | %.2f h | %d trechos |' % (sum(a['minutos'] for a in R['already']) / 60, len(R['already'])))
    if R['residue']:
        L.append('| Abaixo do mínimo (não lançar) | %.2f h | %d trechos < %ds |' % (sum(p['segundos'] for p in R['residue']) / 3600, len(R['residue']), P['minimo_seg']))
    L += ['', '## 2. Por dia', '', '| Dia | Agentes sem sobreposição (h) | Dono (h) | Dono sem empresa definida (h) |', '|---|---|---|---|']
    ow_d = defaultdict(float)
    ow_dn = defaultdict(float)
    for o in R['owner']:
        for d, m in day_split(o['inicio'], o['fim']).items():
            if o['empresa'] == P['empresa'] or not P['empresa']:
                ow_d[d] += m
            else:
                ow_dn[d] += m
    for d in sorted(set(by_day) | set(ow_d) | set(ow_dn)):
        L.append('| %s | %.2f | %.2f | %.2f |' % (d, by_day.get(d, 0) / 60, ow_d.get(d, 0) / 60, ow_dn.get(d, 0) / 60))
    L += ['', '## 3. Lançamentos propostos (agentes)', '', '| Task | Agente | Início | Fim | Duração | O que foi feito |', '|---|---|---|---|---|---|']
    for p in sorted(R['proposal'], key=lambda x: (x['task'], x['inicio'])):
        L.append('| %s | %s | %s | %s | %s | %s |' % (p['task'], agentes_of(p['sessoes']), fmt(p['inicio'])[:16], fmt(p['fim'])[11:16] if loc(p['inicio']).date() == loc(p['fim']).date() else fmt(p['fim'])[:16],
                                                 hm(p['segundos'] / 60), md_cell(p['descricao'])))
    L += ['', 'Total por task:', '', '| Task | Horas |', '|---|---|']
    for t, m in sorted(by_task.items(), key=lambda x: -x[1]):
        L.append('| %s | %.2f |' % (t, m / 60))
    L += ['', '## 4. Tempo do dono nos chats (linha separada)', '', '| Dia | Empresa | Agente | Início | Fim | Min medidos | Msgs | Dúvida |', '|---|---|---|---|---|---|---|---|']
    for o in sorted(R['owner'], key=lambda x: x['inicio']):
        L.append('| %s | %s | %s | %s | %s | %.1f | %d | %s |' % (loc(o['inicio']).strftime('%d/%m'), o['empresa'] or '?', agentes_of(o['sessoes']), fmt(o['inicio'])[11:16], fmt(o['fim'])[11:16], o['minutos'], o['mensagens'], md_cell(o['duvida'])))
    L += ['', '## 5. Pendências: sessões sem task', '',
          '| Sessão | Agente | Tipo | Início | Fim | Min | Sem cobertura | Motivo / candidatas |', '|---|---|---|---|---|---|---|---|']
    for p in sorted(R['pending'], key=lambda x: x['inicio']):
        L.append('| %s | %s | %s | %s | %s | %.1f | %.1f | %s %s |' % (p['sessao'], agentes_of([p['sessao']]), p['tipo'], fmt(p['inicio'])[:16], fmt(p['fim'])[11:16], p['minutos'], p['minutos_sem_cobertura'], md_cell(p['motivo']), ('(' + ', '.join(p['candidatas']) + ')') if p['candidatas'] else ''))
    if R['sem_empresa']:
        L += ['', '## 6. Intervalos sem empresa definida', '', '%d intervalos, %.2f h brutas.' % (len(R['sem_empresa']), sum(dur_min(i['start'], i['end']) for i in R['sem_empresa']) / 60)]
    if R['avisos']:
        L += ['', '## Avisos', ''] + ['- ' + a for a in R['avisos']]
    return '\n'.join(L) + '\n'

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--inicio', required=True, help='AAAA-MM-DD[THH:MM], America/Sao_Paulo')
    ap.add_argument('--fim', required=True, help='exclusivo; AAAA-MM-DD[THH:MM], America/Sao_Paulo')
    ap.add_argument('--empresa', help='chave no mapa de empresas (ex.: acme); sem ela, todas')
    ap.add_argument('--fuso', default='America/Sao_Paulo', help='fuso das datas sem fuso e dos relatórios (padrão America/Sao_Paulo)')
    ap.add_argument('--saida', required=True)
    ap.add_argument('--corte-min', type=float, default=10, help='pausa que quebra o intervalo (padrão 10)')
    ap.add_argument('--minimo-seg', type=int, default=60, help='trecho menor que isso não vira lançamento')
    ap.add_argument('--lancamentos', help='JSON dos lançamentos existentes no ClickUp (agentes), exportado pelo agente')
    ap.add_argument('--lancamentos-dono', help='JSON dos lançamentos existentes do dono')
    ap.add_argument('--mapa', action='append', help='CSV id_sessao,item,task,descricao com ligações já confirmadas (repetível; o primeiro arquivo vence)')
    ap.add_argument('--sessoes', help='ids separados por vírgula (início ou fim do UUID, 8+ hex; aceita prefixo agente:, ex. codex:ab12cd34): só estas sessões entram')
    ap.add_argument('--raiz', action='append', help='pasta de projetos do Claude Code (repetível); padrão: ~/.claude/projects e perfis do Orca')
    ap.add_argument('--raiz-codex', action='append', help='pasta sessions/ do Codex (repetível); padrão: ~/.codex/sessions e perfil do Orca')
    ap.add_argument('--raiz-grok', action='append', help='pasta sessions/ do Grok (repetível); padrão: ~/.grok/sessions')
    ap.add_argument('--raiz-gemini', action='append', help='pasta conversations/ do Antigravity/Gemini (repetível); padrão: ~/.gemini/antigravity-cli e agy-sessions do Orca')
    ap.add_argument('--agentes', help='lista de agentes a medir, separada por vírgula (claude,codex,grok,gemini); padrão: todos')
    ap.add_argument('--empresas', help='mapa de empresas (padrão: $CHRONO_EMPRESAS ou ~/.config/chrono/empresas.json)')
    ap.add_argument('--scrub', help='JSON {regex: substituição} com nomes a mascarar nas descrições')
    ap.add_argument('--ids-clickup', help='JSON {id bruto do ClickUp: id customizado} para URLs app.clickup.com/t/<id bruto>')
    ap.add_argument('--nota', default='', help='texto extra para o topo do .md')
    a = ap.parse_args(argv)
    set_tz(a.fuso)
    R = build(a)
    js = write_outputs(R, a.saida, a.nota)
    tot = sum(l['duracao_min'] for l in js['lancamentos'])
    print('lançamentos: %d (%.2f h) | pendências: %d | tempo do dono: %.2f h | saída: %s' %
          (len(js['lancamentos']), tot / 60, len(js['pendencias']), sum(o['minutos'] for o in js['tempo_dono']) / 60, a.saida))
    return 0

if __name__ == '__main__':
    sys.exit(main())
