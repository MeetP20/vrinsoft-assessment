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

## Assessment acceptance matrix

See [ACCEPTANCE_CRITERIA.md](ACCEPTANCE_CRITERIA.md) for a requirement-by-requirement status against the original candidate brief, validation evidence, outstanding gaps and submission checklist.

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

Task 1 was run on a Docker-enabled Ubuntu workstation. The image built successfully at **138.24 MB**, the configured runtime user was `10001:10001`, `GET /health` returned HTTP 200, and the first `POST /orders` returned HTTP 201.

Trivy 0.77.0 reported **87 HIGH/CRITICAL OS-package findings (85 HIGH, 2 CRITICAL)**. The Python dependency scan reported no findings. The image meets the size and functional checks but does not meet the no-critical-vulnerabilities condition; this limitation is documented rather than suppressed. The original starter image size was not measured, so no before/after reduction is claimed.

See [docs/task-1-containerization.md](docs/task-1-containerization.md) for full implementation details, exact findings, reproduction commands, and remediation notes. The verification helper remains available at `scripts/verify-task1.sh`; run it from the repository root after configuring `.env`.


## Task 2 — Terraform infrastructure

The AWS infrastructure modules, dev/prod environments, design notes, and local validation procedure are under [infra/terraform](infra/terraform/README.md). Run the validation script with:

~~~bash
bash scripts/validate-task2.sh
~~~

Terraform checks are static/local only; no AWS resources have been applied. Validation results must be recorded after running the commands on the candidate workstation.


## Task 3 — Kubernetes (Helm)

The Helm chart and environment values are in [k8s/orders-api](k8s/orders-api/README.md). Implementation details and local kind validation steps are in [docs/task-3-kubernetes.md](docs/task-3-kubernetes.md). The chart passed Helm lint and kubeconform schema validation for dev/prod (8 valid resources per environment), template rendering, Kubernetes server-side dry-run, local Kind deployment, API CRUD/metrics smoke tests, database-failure readiness checks, PostgreSQL persistence after restart, and a rolling-restart availability test (60 successful health requests, 0 failures). Multi-node topology spreading remains unverified because the local Kind cluster has one node. No production deployment was performed. See [Task 3 validation record](docs/task-3-kubernetes.md).


## Task 4 — CI/CD

GitHub Actions workflows are under [.github/workflows](.github/workflows). The pull-request pipeline runs Python lint/tests, Terraform format/validation/TFLint/Checkov, Helm/kubeconform validation, and a Trivy image report. On pushes to main, the same commit-SHA-tagged image is published to GHCR. Dev deployment and manually approved production promotion are currently explicit hand-off stubs because no remote cluster credentials are configured. The Trivy check is report-only by decision; two Critical base-image findings remain. Terraform plan is not run without AWS or LocalStack. See [Task 4 CI/CD report](docs/task-4-cicd.md).
