# project-ledger — para quem não usa Claude Code

O guia passo a passo (criar, aceitar, reavaliar) está em `templates/como-adicionar.md`; no repositório consumidor ele fica em `docs/adr/_como-adicionar.md`. Instalação à mão, a partir da raiz do repo consumidor:

```bash
S=<caminho desta skill>
mkdir -p docs/adr scripts .github
cp "$S/scripts/check-adr.sh" scripts/ && chmod +x scripts/check-adr.sh
cp "$S/templates/como-adicionar.md" docs/adr/_como-adicionar.md
cp "$S/templates/adr.md" docs/adr/_modelo.md
cat "$S/templates/pr-checklist.md" >> .github/pull_request_template.md   # cria o arquivo se não existir
cp "$S/templates/pre-push" .git/hooks/pre-push && chmod +x .git/hooks/pre-push   # opcional
```

Opcional (só com GitHub Actions): `templates/ci-check-adr.yml` → `.github/workflows/check-adr.yml`. O protocolo de numeração não depende dele: veja `conventions.md`, "Numeração sem colisão".
