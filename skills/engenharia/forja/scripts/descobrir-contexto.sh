#!/usr/bin/env bash
# descobrir-contexto.sh — mapeia o harness do repositório para a skill forja, sem rodar nada.
# Uso: bash descobrir-contexto.sh [repo-dir] [--rascunho]
#   --rascunho  imprime, no formato de templates/gates.md, a tabela "## Comandos" montada só com
#               scripts que existem no repo (para o usuário confirmar; nunca grava arquivo).
# Só leitura. Exit 0 = arquivo de gates encontrado · 2 = sem arquivo de gates · 3 = diretório inválido.
set -uo pipefail

root="."; rascunho=0
for a in "$@"; do
  case "$a" in
    --rascunho) rascunho=1 ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) root="$a" ;;
  esac
done
command -v python3 >/dev/null || { echo "python3 ausente: sem leitura de package.json" >&2; py=0; } && py=${py:-1}
cd "$root" 2>/dev/null || { echo "diretório inválido: $root" >&2; exit 3; }

pm() {
  if   [[ -f bun.lockb || -f bun.lock ]]; then echo bun
  elif [[ -f pnpm-lock.yaml ]]; then echo pnpm
  elif [[ -f yarn.lock ]]; then echo yarn
  elif [[ -f package-lock.json ]]; then echo npm
  else echo "?"; fi
}

echo "== repo: $(basename "$PWD") · branch: $(git branch --show-current 2>/dev/null | grep . || git rev-parse --short HEAD 2>/dev/null || echo '?') · pm: $(pm)"
stacks=""
for f in go.mod Cargo.toml pyproject.toml pom.xml build.gradle build.gradle.kts Gemfile composer.json .gitlab-ci.yml; do [[ -f $f ]] && stacks="$stacks $f"; done
[[ -n "$stacks" ]] && echo "   outras stacks/CI:$stacks (sem rascunho automático: monte os comandos do README/CI)"

echo ""
echo "-- regras do repo (mandam sobre a skill)"
for f in CLAUDE.md AGENTS.md .claude/CLAUDE.md; do
  [[ -f "$f" ]] && echo "   $f ($(wc -l < "$f" | tr -d ' ') linhas)"
done

echo ""
echo "-- arquivo de gates"
gates=""
if [[ -f .claude/gates.md ]]; then
  gates=.claude/gates.md
  echo "   .claude/gates.md · $(tr -d '\r' < .claude/gates.md | grep -m1 -E '^Versão:' || echo 'sem linha Versão')"
  for s in 'Comandos' 'Regras de negócio' 'Regras de segurança' 'Classe crítica' 'Bloqueia deploy' 'Autorização de deploy'; do
    tr -d '\r' < .claude/gates.md | grep -qE "^## $s\$" || echo "   ⚠️  seção ausente: ## $s"
  done
  echo "   regras: $(grep -cE '^- RN-[0-9]+' .claude/gates.md) RN · $(grep -cE '^- RS-[0-9]+' .claude/gates.md) RS"
  grep -qE '^\|[[:space:]]*Id[[:space:]]*\|[[:space:]]*Família[[:space:]]*\|' .claude/gates.md || echo "   ⚠️  tabela ## Comandos sem a coluna Família"
else
  echo "   ausente (.claude/gates.md)"
  ls .claude/gates.* gates.md GATES.md 2>/dev/null | sed 's#^#   ⚠️  nome fora do padrão: #'
fi

echo ""
echo "-- ADRs"
adr=""
for d in docs/adr docs/adrs docs/decisions adr doc/adr architecture/decisions; do
  [[ -d "$d" ]] && { adr="$d"; break; }
done
if [[ -n "$adr" ]]; then
  echo "   $adr · $(find "$adr" -maxdepth 1 -name '*.md' ! -iname 'README.md' | wc -l | tr -d ' ') arquivo(s); últimos:"
  find "$adr" -maxdepth 1 -name '*.md' ! -iname 'README.md' | sort | tail -3 | sed 's#^#     #'
else
  echo "   nenhum diretório de ADR (project-ledger faz o bootstrap)"
fi

echo ""
echo "-- especificações"
nspec=0
for d in docs/specs docs/spec specs spec docs/features .claude/specs; do
  [[ -d "$d" ]] && { echo "   $d · $(find "$d" -name '*.md' | wc -l | tr -d ' ') arquivo(s)"; nspec=1; }
done
[[ $nspec -eq 0 ]] && echo "   nenhum diretório de spec"

echo ""
echo "-- scripts de qualidade (raiz, apps/*, packages/*)"
for p in . apps/*/ packages/*/; do
  p="${p%/}"
  [[ -f "$p/package.json" && $py -eq 1 ]] || continue
  python3 - "$p" <<'PY'
import json, sys, re
p = sys.argv[1]
try:
    d = json.load(open(f"{p}/package.json"))
except (ValueError, OSError):
    sys.exit(print(f"   {p}: package.json inválido"))
pat = re.compile(r'lint|type-?check|tsc|test|e2e|build|gates|audit|format|prisma')
# só os nomes: o corpo do script pode carregar URL, senha ou token inline
print(f"   {p}: " + ", ".join(k for k in (d.get('scripts') or {}) if pat.search(k)))
PY
done
# só o nome do alvo: a receita inline (`alvo: ; cmd`) pode carregar URL, senha ou token
[[ -f Makefile ]] && grep -oE '^(lint|test|typecheck|build|gates|check)[a-zA-Z0-9_-]*:' Makefile | sed -e 's#:$##' -e 's#^#   Makefile: #'

echo ""
echo "-- CI, PR template, schema, ecossistema"
ls .github/workflows/*.y*ml 2>/dev/null | sed 's#^#   ci: #'
ls .github/PULL_REQUEST_TEMPLATE.md .github/pull_request_template.md 2>/dev/null | sed 's#^#   pr-template: #'
find . -maxdepth 5 -name schema.prisma -not -path '*/node_modules/*' 2>/dev/null | sed 's#^#   prisma: #'
dir="$PWD"
for _ in 1 2 3 4; do
  [[ -f "$dir/.claude/ecossistema.json" ]] && { echo "   ecossistema: .claude/ecossistema.json encontrado acima do repo"; break; }
  dir="$(dirname "$dir")"
done
command -v ps >/dev/null && echo "   processos node ativos: $(ps aux | grep -cE '[n]ode')"

if [[ $rascunho -eq 1 && $py -eq 1 && -f package.json ]]; then
  echo ""
  echo "-- RASCUNHO da tabela ## Comandos (só scripts existentes; famílias seguranca e negocio e as regras RN/RS saem da entrevista, não daqui)"
  python3 - "$(pm)" <<'PY'
import json, sys
pm = sys.argv[1] if sys.argv[1] != "?" else "<pm>"  # sem lockfile, o gerenciador é pergunta
try:
    s = json.load(open("package.json")).get("scripts") or {}
except (ValueError, OSError):
    s = {}
rows = [
  ("gates", "pr+deploy"), ("lint", "pr+deploy"), ("typecheck", "pr+deploy"), ("type-check", "pr+deploy"),
  ("test:ci", "pr+deploy"), ("test", "pr+deploy"), ("test:e2e", "deploy"), ("build", "deploy"),
]
# lint com outro nome (ex.: lint:prettier:check): prefere a variante que só confere, nunca a que corrige
if "lint" not in s:
    chk = [k for k in s if "lint" in k and "check" in k] or [k for k in s if k.startswith("lint") and "fix" not in k]
    if chk: rows.insert(1, (chk[0], "pr+deploy"))
if "test:ci" in s: rows = [r for r in rows if r[0] != "test"]
print("| Id | Família | Comando | Fase | Bloqueia | Quando |")
print("|---|---|---|---|---|---|")
for name, fase in rows:
    if name in s:
        extra = ""
        if name.startswith("test"):
            if "jest" in s[name] and "maxWorkers" not in s[name]: extra = " -- --maxWorkers=2"
            if "vitest" in s[name]: extra = "" if "--run" in s[name] else " -- --run"
            if "ng test" in s[name]: extra = " -- --watch=false --browsers=ChromeHeadless"
        print(f"| {name} | qualidade | `{pm} run {name}{extra}` | {fase} | sim | sempre |")
print(f"| audit | seguranca | `{pm} audit {'--level high' if pm == 'yarn' else '--audit-level=high'}` | deploy | não | package.json |")
PY
fi

[[ -n "$gates" ]] && exit 0 || exit 2
