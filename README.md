# ShopLite orders-api — DevOps practical assessment

This repository hardens and packages the provided Flask/PostgreSQL orders API and adds the infrastructure, Kubernetes, delivery, and observability artifacts required by the assessment. See [AI_HANDOFF_CONTEXT.md](AI_HANDOFF_CONTEXT.md) for the detailed requirements checklist, implementation decisions, progress, and continuation instructions.

## Application endpoints

| Endpoint | Purpose |
| --- | --- |
| `GET /health` | Liveness: process is up |
| `GET /ready` | Readiness: returns 503 when PostgreSQL is unreachable |
| `GET /orders` | Lists the latest 100 orders |
| `POST /orders` | Creates an order, e.g. `{"item":"book","quantity":2}` |
| `GET /metrics` | Prometheus request count and latency metrics |

## Local container run (Task 1)

Requires Docker Engine and the Docker Compose plugin.

```bash
cp .env.example .env
# Edit .env and set DB_PASSWORD to a long random local-only value.
docker compose up --build -d
docker compose ps

curl -f http://localhost:8080/health
curl -f http://localhost:8080/ready
curl -i -X POST http://localhost:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"item":"book","quantity":2}'
curl -f http://localhost:8080/orders
curl -f http://localhost:8080/metrics
```

The Compose app waits for the PostgreSQL health check. The image entrypoint also retries the database connection and initializes the schema before starting Gunicorn. The runtime uses UID/GID 10001, a read-only root filesystem, dropped Linux capabilities, and a health check. Database credentials are passed at runtime and are not baked into the image. **Never commit `.env`.**

Stop the stack with `docker compose down`; remove the local database volume only when you intentionally want to delete local data: `docker compose down -v`.

## Tests

```bash
python -m pip install -r app/requirements-dev.txt
(cd app && pytest -q)
```

## Assessment implementation status

See [AI_HANDOFF_CONTEXT.md](AI_HANDOFF_CONTEXT.md) for the detailed Task 1–5 checklist and verification status. Do not treat an artifact as verified until its corresponding command has been run and its output recorded.

## Tool choices (planned)

- AWS, Terraform, EKS, ECR, RDS PostgreSQL, AWS Secrets Manager
- Helm for Kubernetes packaging
- GitHub Actions for CI/CD, using AWS OIDC rather than long-lived cloud keys
- Prometheus and Grafana for metrics and dashboards
- kind for local Kubernetes validation

## AI assistance disclosure

AI assistance was used to review the assessment requirements, suggest implementation structure, draft configuration and documentation, and troubleshoot. Generated changes must be reviewed and validated by the candidate. No test, image scan, Terraform plan, cluster deployment, or cloud result is claimed unless corresponding evidence is recorded in this repository.

## Known validation gaps

Task 1 has since been verified on a Docker-enabled Ubuntu workstation. The image builds to 138.24 MB and the API health check and first order-creation request succeed. Trivy reports 87 HIGH/CRITICAL OS-package findings, including 2 CRITICAL; this is an acknowledged security gap, not a clean scan. See [Task 1 verification report](docs/task-1-containerization.md) for the test results, findings, limitations, and reproduction commands.

### Task 1 verification

After installing Docker Engine and the Docker Compose v2 plugin, run:

```bash
cp .env.example .env
# Edit .env and set a unique local DB_PASSWORD.
./scripts/verify-task1.sh
```

The script validates Compose configuration, builds and starts the stack, checks readiness, creates and reads back an order, reports the final image size and configured user, and runs Trivy (preferred) or Grype when installed. It fails if the image is 150 MB or larger (decimal MB, matching the assessment wording). If neither scanner is installed, the script explicitly reports that the vulnerability scan remains unverified. The script leaves the stack running for inspection; stop it with `docker compose down`.

Install Trivy using the official installation instructions for your Ubuntu release, then rerun the script. Save the complete terminal output as assessment evidence. The original starter image size has not been measured yet; a valid before/after comparison requires building the original Dockerfile with the original source in a Docker-enabled environment and recording both image sizes under the same measurement method.
# vrinsoft-assessment
