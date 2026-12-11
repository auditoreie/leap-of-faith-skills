#!/usr/bin/env python3
"""Inventário de rotas NestJS: guard global, rotas com guard, sem guard e públicas declaradas.

Uso: python3 rotas_nest.py <raiz-do-codigo> [--public-decorators Public,PublicRoute,IsPublic]
Saída: resumo + lista de rotas sem guard e sem decorator de rota pública.
Heurística (grep estrutural), não substitui leitura: confirme cada achado no arquivo:linha.
"""
import os
import re
import sys

root = sys.argv[1]
pub = ['Public', 'PublicRoute', 'IsPublic', 'AllowAnonymous', 'SkipAuth']
if '--public-decorators' in sys.argv:
    pub = sys.argv[sys.argv.index('--public-decorators') + 1].split(',')

HTTP = re.compile(r'^\s*@(Get|Post|Put|Patch|Delete|All|Options|Head)\(([^)]*)\)')
CTRL = re.compile(r'^\s*@Controller\(([^)]*)\)')
GUARD = re.compile(r'@UseGuards\(|@Auth\(|@Roles\(|@AuthenticationOnly\(|@OwnerOnly\(')
PUB = re.compile(r'@(' + '|'.join(pub) + r')\b')
SKIP_DIRS = {'node_modules', 'dist', '.git', 'coverage'}

global_guard = []
rows = []
for dp, dn, fn in os.walk(root):
    dn[:] = [d for d in dn if d not in SKIP_DIRS]
    for f in fn:
        if not f.endswith('.ts') or f.endswith('.spec.ts') or f.endswith('.test.ts'):
            continue
        p = os.path.join(dp, f)
        try:
            lines = open(p, encoding='utf-8', errors='ignore').read().splitlines()
        except OSError:
            continue
        txt = '\n'.join(lines)
        if 'APP_GUARD' in txt and ('provide: APP_GUARD' in txt or 'provide:APP_GUARD' in txt):
            global_guard.append(p)
        if '@Controller(' not in txt:
            continue
        class_guard = False
        class_pub = False
        prefix = ''
        pending = []
        for i, line in enumerate(lines, 1):
            m = CTRL.match(line)
            if m:
                prefix = m.group(1).strip().strip('\'"`')
                block = ' '.join(pending + [line])
                class_guard = bool(GUARD.search(block))
                class_pub = bool(PUB.search(block))
                pending = []
                continue
            if re.match(r'^\s*export\s+class\s', line):
                # decorators after @Controller and before class
                block = ' '.join(pending)
                class_guard = class_guard or bool(GUARD.search(block))
                class_pub = class_pub or bool(PUB.search(block))
                pending = []
                continue
            h = HTTP.match(line)
            if h:
                # look back over decorators of this method
                j = i - 2
                deco = [line]
                k = i
                while k < len(lines) and lines[k].strip().startswith('@'):
                    deco.append(lines[k]); k += 1
                # volta até o fim do método anterior ('}' sozinho na linha), outra rota ou a classe
                while j >= 0 and not re.match(r'^\s{0,4}}\s*$', lines[j]) and not HTTP.match(lines[j]) \
                        and not re.match(r'^\s*export\s+class\s', lines[j]):
                    deco.append(lines[j]); j -= 1
                block = ' '.join(deco)
                path = h.group(2).strip().strip('\'"`')
                rows.append((p, i, h.group(1).upper(), '/' + '/'.join(x for x in (prefix, path) if x),
                             class_guard or bool(GUARD.search(block)), class_pub or bool(PUB.search(block))))
                continue
            if line.strip().startswith('@'):
                pending.append(line)

print(f'guard global (APP_GUARD): {"sim" if global_guard else "não"} {" ".join(os.path.relpath(g, root) for g in global_guard[:3])}')
print(f'rotas: {len(rows)} | com guard: {sum(1 for r in rows if r[4])} | públicas declaradas: {sum(1 for r in rows if r[5])} | sem guard e sem declaração: {sum(1 for r in rows if not r[4] and not r[5])}')
for p, i, m, path, g, pb in rows:
    if not g and not pb:
        print(f'  SEM GUARD  {m:6} {path:60} {os.path.relpath(p, root)}:{i}')
