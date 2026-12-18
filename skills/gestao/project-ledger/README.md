# project-ledger — para quem não usa Claude Code

O guia passo a passo (criar, aceitar, reavaliar) está em `templates/como-adicionar.md`; no repositório consumidor ele fica em `docs/adr/_como-adicionar.md`. Instalação à mão, a partir da raiz do repo consumidor:

```bash
S=<caminho desta skill>
mkdir -p docs/adr scripts .github
cp "$S/scripts/check-adr.sh" scripts/ && chmod +x scripts/check-adr.sh
cp "$S/templates/como-adicionar.md" docs/adr/_como-adicionar.md
cp "$S/templates/adr.md" docs/adr/_modelo.md
cat "$S/templates/pr-checklist.md" >> .github/pull_request_template.md   # cria o arquivo se não existir
cp "$S/templates/pre-push-adr.sh" scripts/pre-push-adr.sh   # opcional: veja "Hook de pre-push" abaixo
```

Opcional (só com GitHub Actions): `templates/ci-check-adr.yml` → `.github/workflows/check-adr.yml`. O protocolo de numeração não depende dele: veja `conventions.md`, "Numeração sem colisão".

## Hook de pre-push (opcional)

Nunca sobrescreva um hook existente. O caminho efetivo respeita `core.hooksPath` e worktrees:

```bash
H=$(git rev-parse --git-path hooks)
if [ -e "$H/pre-push" ]; then
  echo "Já existe $H/pre-push: componha (abaixo), não sobrescreva."
else
  mkdir -p "$H" && printf '#!/usr/bin/env bash\nexec bash "$(git rev-parse --show-toplevel)/scripts/pre-push-adr.sh"\n' > "$H/pre-push" && chmod +x "$H/pre-push"
fi
```

Já existe um hook? Componha com guarda: o ADR só roda se o bloco anterior teve sucesso, e ambos recebem as refs (stdin). Cole o código existente dentro do subshell; um `exit N` dele só encerra o subshell e o código é devolvido:

```bash
# compor-inicio
refs=$(cat)
printf '%s\n' "$refs" | (
  : # ... cole aqui o código existente do hook (pode terminar em exit N) ...
) || exit $?
printf '%s\n' "$refs" | bash "$(git rev-parse --show-toplevel)/scripts/pre-push-adr.sh" || exit $?
# compor-fim
```
