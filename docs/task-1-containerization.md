# Task 1 — Containerization and Image Security

**Status:** Functionally verified; vulnerability remediation remains an acknowledged gap.

## Objective

Package the Flask orders API and PostgreSQL integration into a production-oriented container setup that is reproducible, configurable, non-root, and small enough to meet the assessment's image-size target.

## Implementation

### Application image

- Multi-stage Docker build with separate dependency-builder and runtime stages.
- Pinned Python base tag: `python:3.12-slim-bookworm`.
- Python dependencies are installed from `app/requirements.txt` in the builder stage and copied into the runtime image.
- Gunicorn is used as the WSGI server instead of Flask's development server.
- Runtime process uses the unprivileged UID/GID `10001:10001`.
- Container exposes port `8080` and includes a Docker health check against `/health`.
- The entrypoint waits for PostgreSQL, creates the orders table if needed, and then starts the configured process.

### Compose environment

- PostgreSQL uses the `postgres:16.6` image tag and a persistent named volume.
- The database health check uses `pg_isready`; the API service depends on the database's healthy status.
- Database credentials are injected through environment variables. The local `.env` file is ignored by Git; `.env.example` documents the required configuration.
- The API container uses a read-only root filesystem, a writable temporary filesystem at `/tmp`, drops Linux capabilities, and enables `no-new-privileges`.

### Build hygiene

- `.dockerignore` excludes local and unnecessary files from the Docker build context.
- Dependency manifests are copied before application source to improve Docker layer caching.
- Secrets are not embedded in the Dockerfile or image.

## Verification results

The following checks were run locally on the Docker-enabled Ubuntu workstation.

| Check | Result |
| --- | --- |
| Image build | Passed |
| Image size | **138.24 MB** (Docker image size reported in decimal MB) |
| Assessment size threshold | Passed — below 150 MB |
| `GET /health` | HTTP 200; returned `{"status":"ok"}` |
| `POST /orders` | HTTP 201; created an order successfully |
| Runtime user | `10001:10001` |
| Python dependency scan | 0 findings reported by Trivy |
| OS package vulnerability scan | 87 HIGH/CRITICAL findings, including 2 CRITICAL |

### Functional test commands

```bash
curl -i http://localhost:8080/health

curl -i -X POST http://localhost:8080/orders \
  -H "Content-Type: application/json" \
  -d '{"item":"book","quantity":2}'

docker image inspect vrinsoft-assessment-app:latest \
  --format 'Configured user: {{.Config.User}}'

docker image inspect vrinsoft-assessment-app:latest \
  --format 'Image size: {{.Size}} bytes'
```

Observed API results:

- Health endpoint returned HTTP 200 with `{"status":"ok"}`.
- Order creation returned HTTP 201 with an order ID and the submitted item and quantity.

## Trivy findings and limitation

Trivy 0.77.0 scanned the image based on Debian 12.15 and identified **87 HIGH/CRITICAL findings (85 HIGH and 2 CRITICAL)** in OS packages. The Python dependency scan reported no findings.

The two reported critical findings were:

- `CVE-2025-7458` in `libsqlite3-0` — reported as affected.
- `CVE-2023-45853` in `zlib1g` — reported as `will_not_fix`.

The scan also reported high-severity findings in system libraries and utilities, including Kerberos-related packages and ncurses. Some findings had deferred fixes or no available fix in the scanned distribution metadata.

An attempt to upgrade OS packages increased the image size to approximately 205.33 MB, exceeding the assessment's 150 MB limit. That change was not retained. The final image therefore meets the size and functional requirements, but **does not meet the no-critical-vulnerabilities condition**.

This is an explicit security limitation, not a clean scan or a claim that the image is vulnerability-free. Further remediation should evaluate a newer supported base distribution or hardened/minimal runtime, then rerun the complete functional tests, image-size measurement, and vulnerability scan. Findings should not be hidden using ignore rules.

## Baseline comparison

The original starter image size was not measured under the same environment and measurement method. A before/after size reduction is therefore not claimed.

## Reproduction

From the repository root:

```bash
cp .env.example .env
# Set DB_PASSWORD in .env to a strong local-only value.
docker compose up --build -d
docker compose ps

curl -f http://localhost:8080/health
curl -i -X POST http://localhost:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"item":"book","quantity":2}'

trivy image --scanners vuln --severity HIGH,CRITICAL \
  vrinsoft-assessment-app:latest
```

Stop the services with `docker compose down`. Use `docker compose down -v` only when intentionally deleting the local PostgreSQL volume.

## Conclusion

Task 1's container build, non-root runtime, Compose database readiness, API health check, first order creation, and image-size target were verified. The image's OS-package vulnerability findings remain outstanding and are documented above for transparent assessment review.
