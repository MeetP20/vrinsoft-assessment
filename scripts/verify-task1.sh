#!/usr/bin/env bash
# Build and exercise the Task 1 Docker Compose stack. Does not delete volumes.
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

for cmd in docker curl python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: required command '$cmd' was not found." >&2
    exit 2
  fi
done

if ! docker compose version >/dev/null 2>&1; then
  echo "ERROR: Docker Compose v2 plugin is required (docker compose)." >&2
  exit 2
fi

if [[ ! -f .env ]]; then
  echo "ERROR: .env is missing. Run: cp .env.example .env, then set DB_PASSWORD." >&2
  exit 2
fi

printf '\n== Compose configuration ==\n'
docker compose config --quiet

printf '\n== Build and start ==\n'
docker compose up -d --build

printf '\n== Wait for application health ==\n'
ready=0
for attempt in $(seq 1 30); do
  if curl --silent --show-error --fail http://127.0.0.1:8080/health >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 2
done
if [[ "$ready" -ne 1 ]]; then
  echo "ERROR: app did not become healthy within 60 seconds." >&2
  docker compose ps
  docker compose logs --no-color --tail=100 db app
  exit 1
fi
curl --fail --silent http://127.0.0.1:8080/ready
printf '\n'

printf '\n== First-write smoke test ==\n'
response="$(curl --fail --silent --show-error \
  -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"item":"task1-smoke-test","quantity":2}')"
printf '%s\n' "$response"
python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert d.get("item")=="task1-smoke-test" and d.get("quantity")==2 and d.get("id") is not None' "$response"

printf '\n== Read-back smoke test ==\n'
orders="$(curl --fail --silent --show-error http://127.0.0.1:8080/orders)"
printf '%s\n' "$orders"
python3 -c 'import json,sys; rows=json.loads(sys.argv[1]); assert any(r.get("item")=="task1-smoke-test" for r in rows)' "$orders"

printf '\n== Runtime image details ==\n'
image_id="$(docker compose images -q app | head -n 1)"
if [[ -z "$image_id" ]]; then
  echo "ERROR: could not determine app image ID." >&2
  exit 1
fi
docker image inspect "$image_id" --format 'Image={{.RepoTags}} SizeBytes={{.Size}} User={{.Config.User}}'
size_bytes="$(docker image inspect "$image_id" --format '{{.Size}}')"
size_mb="$(python3 -c 'import sys; print(f"{int(sys.argv[1]) / 1000 / 1000:.2f}")' "$size_bytes")"
echo "Runtime image size: ${size_mb} MB"
if python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) < 150 else 1)' "$size_mb"; then
  echo "Image-size acceptance (<150 MB): PASS"
else
  echo "Image-size acceptance (<150 MB): FAIL" >&2
  exit 1
fi

printf '\n== Container health and user ==\n'
docker compose ps
container_id="$(docker compose ps -q app)"
docker inspect "$container_id" --format 'State={{.State.Status}} Health={{if .State.Health}}{{.State.Health.Status}}{{else}}not-configured{{end}} ConfigUser={{.Config.User}}'

printf '\n== Vulnerability scan ==\n'
if command -v trivy >/dev/null 2>&1; then
  trivy image --exit-code 1 --severity CRITICAL "$image_id"
elif command -v grype >/dev/null 2>&1; then
  grype "$image_id" --fail-on critical
else
  echo "WARNING: neither trivy nor grype is installed; vulnerability scan remains NOT VERIFIED." >&2
fi

printf '\nTASK 1 CONTAINER/COMPOSE SMOKE TESTS PASSED. Review scan output and record evidence before marking Task 1 fully complete.\n'
echo "The stack is left running. Stop it with: docker compose down"
echo "Do not use 'docker compose down -v' unless you intend to delete the local PostgreSQL data."
