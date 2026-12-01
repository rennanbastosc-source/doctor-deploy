#!/bin/sh
# Quality da própria skill: o self-check (os e2e de Go e Rails são locais, fora do repo).
set -e
cd "$(dirname "$0")/.."
# O CI instala o lizard; sem ele os testes da camada cc do self-check pulam calados.
command -v lizard >/dev/null 2>&1 || [ -z "${DOCTOR_DEPLOY_SKIP_FILE:-}" ] \
  || echo "lizard: ausente, testes da camada cc do self-check pulados" >> "$DOCTOR_DEPLOY_SKIP_FILE"
sh self-check.sh
