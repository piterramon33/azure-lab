#!/usr/bin/env bash
# Pasa en local las mismas comprobaciones que el pipeline de GitHub
# (.github/workflows/terraform-ci.yml), sin Azure ni credenciales.
#
#   ./scripts/check.sh            todos los proyectos
#   ./scripts/check.sh 03-backup-dr 08-monitoring-cost
#
# Necesita Terraform. tflint, checkov y gitleaks son opcionales: si no están
# instalados, ese paso se salta y se avisa al final.
# En Windows funciona desde Git Bash.

set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
root=$(pwd)

if ! command -v terraform >/dev/null 2>&1; then
  echo "Falta Terraform: https://developer.hashicorp.com/terraform/install" >&2
  exit 1
fi

if [ $# -gt 0 ]; then
  projects=("$@")
else
  # Igual que el pipeline: un proyecto es una carpeta con un providers.tf.
  mapfile -t projects < <(find . -mindepth 2 -maxdepth 2 -name providers.tf -exec dirname {} \; | sed 's|^\./||' | sort)
fi

failed=()
skipped=()

step() {
  local name=$1
  shift
  printf '\n== %s\n' "$name"
  if "$@"; then
    echo "   ok"
  else
    echo "   FALLA"
    failed+=("$name")
  fi
}

step "Formato" terraform fmt -check -recursive -diff

for p in "${projects[@]}"; do
  if [ ! -f "$p/providers.tf" ]; then
    echo "No es un proyecto de Terraform: $p" >&2
    failed+=("$p (no existe)")
    continue
  fi
  step "$p" bash -c "cd '$p' && terraform init -backend=false -input=false >/dev/null && terraform validate && terraform test"
done

if command -v tflint >/dev/null 2>&1; then
  step "tflint" tflint --recursive --config "$root/.tflint.hcl" --format compact
else
  skipped+=("tflint")
fi

if command -v checkov >/dev/null 2>&1; then
  step "checkov" checkov --directory . --framework terraform --compact --quiet
else
  skipped+=("checkov")
fi

if command -v gitleaks >/dev/null 2>&1; then
  step "gitleaks" gitleaks git . --redact --no-banner
else
  skipped+=("gitleaks")
fi

echo
if [ ${#skipped[@]} -gt 0 ]; then
  echo "Sin instalar, no se comprobó: ${skipped[*]}"
fi
if [ ${#failed[@]} -gt 0 ]; then
  echo "Fallaron: ${failed[*]}"
  exit 1
fi
echo "Todo correcto."
