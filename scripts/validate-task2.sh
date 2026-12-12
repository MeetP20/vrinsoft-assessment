#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

for command in terraform tflint checkov; do
  if ! command -v "$command" >/dev/null 2>&1; then
    echo "ERROR: required command '$command' is not installed." >&2
    exit 1
  fi
done

echo "== Terraform formatting =="
terraform fmt -recursive infra/terraform
terraform fmt -check -recursive infra/terraform

for environment in dev prod; do
  echo "== Terraform init ($environment; backend disabled) =="
  terraform -chdir="infra/terraform/environments/$environment" init -backend=false -input=false

  echo "== Terraform validate ($environment) =="
  terraform -chdir="infra/terraform/environments/$environment" validate
done

echo "== TFLint initialization =="
tflint --init --config "$ROOT_DIR/.tflint.hcl"

echo "== TFLint =="
tflint --recursive --config "$ROOT_DIR/.tflint.hcl" --chdir "$ROOT_DIR/infra/terraform"

echo "== Checkov =="
checkov -d "$ROOT_DIR/infra/terraform" --framework terraform --config-file "$ROOT_DIR/.checkov.yaml"

echo "All configured Task 2 validation commands completed successfully."
echo "This script does not create or modify AWS infrastructure."
