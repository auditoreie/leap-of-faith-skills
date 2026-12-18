#!/usr/bin/env bash
# Hook OPCIONAL de pre-push: roda scripts/check-adr.sh antes de publicar.
# Instalação (nunca sobrescreve hook existente; veja README.md da skill):
#   cp templates/pre-push-adr.sh scripts/pre-push-adr.sh   # cópia versionada no repo
#   e chame-a do hook efetivo (`git rev-parse --git-path hooks`)/pre-push, preservando stdin e código de saída.
# Lê as refs do pre-push em stdin. Vira estrito ao empurrar para main/master (ou refs de
# ADR_ESTRITO_REFS, separadas por espaço) e quando ADR_ESTRITO=1. Só roda se houver docs/adr
# e scripts/check-adr.sh no repositório.
raiz=$(git rev-parse --show-toplevel) || exit 0
[ -x "$raiz/scripts/check-adr.sh" ] || [ -f "$raiz/scripts/check-adr.sh" ] || exit 0
[ -d "$raiz/docs/adr" ] || exit 0
refs=${ADR_ESTRITO_REFS:-"refs/heads/main refs/heads/master"}
estrito=${ADR_ESTRITO:-0}
while read -r _ _ remote_ref _; do
  for r in $refs; do [ "$remote_ref" = "$r" ] && estrito=1; done
done
if [ "$estrito" = 1 ]; then
  bash "$raiz/scripts/check-adr.sh" "$raiz/docs/adr" --estrito
else
  bash "$raiz/scripts/check-adr.sh" "$raiz/docs/adr"
fi
