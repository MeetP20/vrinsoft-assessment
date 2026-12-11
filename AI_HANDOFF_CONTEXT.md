# ShopLite DevOps Practical Assessment — AI Handoff Context

> **Purpose:** This is the persistent working memory for any AI assistant continuing this assessment. Read this file first, then inspect the repository and verify the current state before making changes. Keep this file updated after every meaningful work session so another assistant can continue without repeating work.

## 1. Candidate task and source of truth

The user is completing the **DevOps Practical Assessment – Candidate Brief.docx** for a DevOps Engineer role. The starter project is `orders-api-starter.zip`. The assessment brief is authoritative for requirements; do not silently omit requirements or claim unverified work is complete.

### Scenario

ShopLite is a small e-commerce startup. Make its Python Flask `orders-api` production-ready on Kubernetes in AWS, with automated delivery and monitoring. The application exposes:

- `GET /health` — process liveness
- `GET /ready` — readiness; returns 503 when PostgreSQL is unavailable
- `GET /orders` — list orders
- `POST /orders` — create an order using JSON such as `{"item":"book","quantity":2}`
- `GET /metrics` — Prometheus metrics

The brief says application logic should not need changes; small configuration/logging changes are allowed.

### Assessment structure

- Part A take-home: Tasks 1–5, approximately 4 hours; deadline within 72 hours of receiving the brief.
- Part B: 90-minute live session: 15-minute walkthrough, 45-minute live troubleshooting (Kubernetes/Linux/Terraform), 30-minute system design.
- Reference stack: Docker, Terraform, AWS, Kubernetes, GitHub Actions, Prometheus, Grafana.
- Tool substitutions allowed: GCP/Azure, GitLab CI/Jenkins, Pulumi, Helm/Kustomize. State choices in README.
- No paid cloud resources required; LocalStack, kind, minikube, or free tier are acceptable.
- AI assistants are allowed; disclose AI use in README.
- Honest incomplete work and a clear next-steps list are preferable to rushed claims.

## 2. Full acceptance scope checklist

### Task 1 — Containerization

- [ ] Multi-stage Docker build; slim or distroless runtime.
- [ ] Non-root runtime user.
- [ ] No hardcoded secrets; configuration via environment variables.
- [ ] `.dockerignore`; dependency layer caching.
- [ ] Pin base image to a specific version.
- [ ] Docker health check or explain Kubernetes probes.
- [ ] `docker compose up` waits for database readiness; first POST succeeds.
- [ ] Record image size before/after and Trivy/Grype scan results.
- Acceptance: image under 150 MB; no critical findings or explain each remaining one.

### Task 2 — Terraform IaC

- [ ] VPC in 2 AZs, public/private subnets, NAT; explain lower-cost dev NAT approach.
- [ ] EKS (or justified ECS Fargate), worker nodes in private subnets.
- [ ] Private RDS PostgreSQL, reachable only from cluster; encryption at rest and automated backups.
- [ ] ECR scan-on-push and lifecycle policy.
- [ ] Generated DB password in Secrets Manager or SSM; never in outputs/vars files.
- [ ] Reusable modules and separate dev/prod environments with different sizes.
- [ ] Remote backend and state locking (can be commented for local runs).
- [ ] Least-privilege IAM: pods can read only their own secret.
- [ ] Tags: project, env, owner.
- Acceptance: fmt, validate, tflint; tfsec/checkov no high findings or justified; pin providers/modules.

### Task 3 — Kubernetes

- [ ] Helm chart or Kustomize base + dev/prod overlays; works on kind/minikube.
- [ ] Deployment: at least 2 prod replicas; zero-downtime rolling strategy.
- [ ] Liveness/readiness/startup probes as appropriate.
- [ ] CPU/memory requests and limits with rationale.
- [ ] HPA CPU target, min 2 / max 6.
- [ ] PDB.
- [ ] ConfigMap; explain AWS Secrets Manager integration for prod (K8s Secret acceptable locally).
- [ ] Hardened pod/container security: non-root, read-only root fs, no privilege escalation, drop capabilities.
- [ ] Service + Ingress; TLS configured or documented.
- [ ] NetworkPolicy restricting ingress/egress.
- [ ] Dedicated ServiceAccount; pod spread across nodes/zones.
- Acceptance: helm lint or kustomize build + kubeconform; rolling restart no failed requests; DB outage removes pods from traffic and recovery works.

### Task 4 — CI/CD

PR:
- [ ] Lint + unit tests.
- [ ] Build + scan image; fail critical.
- [ ] Terraform checks/security scan + plan visible to reviewers.
- [ ] Kubernetes manifest validation.

Merge to main:
- [ ] Build once, immutable tag, push registry.
- [ ] Deploy dev + smoke test.
- [ ] Promote same image to prod with manual approval.
- [ ] Automatic rollback on prod deploy/smoke failure.

Other:
- [ ] No long-lived cloud credentials; use OIDC.
- [ ] PR pipeline target under 10 minutes.
- [ ] Concurrency prevents simultaneous deployments to same environment.
- [ ] Pin third-party actions.
- [ ] GitOps is acceptable if promotion/rollback are explained.

### Task 5 — Observability

- [ ] Prometheus + Grafana; scrape `/metrics`.
- [ ] Two SLOs: availability and latency, with reasoning.
- [ ] Alerts: high error rate, high latency, CrashLooping pods, fast SLO error-budget burn; severity + runbook link each.
- [ ] Grafana dashboard JSON: traffic, errors, latency, saturation, pod restarts.
- [ ] Structured JSON logs with request ID; describe central log pipeline.
- [ ] High-error-rate runbook with meaning, first checks, mitigation.
- Acceptance: `promtool check rules`; demonstrate firing alert; avoid paging on brief harmless spikes.

### Submission checklist

- [ ] Push to private Git repo and share with panel, or zip including `.git`.
- [ ] Meaningful commit history.
- [ ] No secrets, credentials, or `.tfstate` committed.
- [ ] README explains how to run each part, design decisions/trade-offs, substitutions, AI use, and next steps.
- [ ] Evidence: pipeline logs, screenshots, or short recording.

## 3. Repository layout and initial contents

Starter repository initially contained:

```text
orders-api-starter/
├── app/
│   ├── app.py
│   ├── requirements.txt
│   ├── requirements-dev.txt
│   └── tests/
│       ├── conftest.py
│       └── test_app.py
├── Dockerfile
├── docker-compose.yml
├── .gitignore
└── README.md
```

Application dependencies in starter:

- Flask 3.0.3
- psycopg2-binary 2.9.9
- prometheus-client 0.20.0
- gunicorn 22.0.0

Starter Dockerfile was not production-ready: floating `python:3`, copied entire repo, ran as root, used Flask dev server, and hardcoded `DB_PASSWORD=SuperSecret123`. Starter Compose used a floating-ish `postgres:16` image and had no DB health check / healthy dependency condition. `app.py` calls `init_db()` only when run as `__main__`, so running Gunicorn requires schema initialization elsewhere.

## 4. Work completed so far

**Current working directory:** `/mnt/data/orders-assessment/orders-api-starter`

Changes made in the first work session:

1. Added `docker/Dockerfile`:
   - Multi-stage build.
   - Python `3.12.8-slim-bookworm` base pinned to a patch release tag.
   - Dependencies installed in builder and copied into runtime.
   - Runtime runs as UID/GID 10001.
   - Gunicorn used instead of Flask development server.
   - Runtime health check probes `/health`.
   - Entrypoint script initializes DB schema after waiting for PostgreSQL.
2. Added `docker/entrypoint.sh`:
   - Retries PostgreSQL connection for up to 30 attempts with 2-second waits.
   - Creates the orders table idempotently, then `exec`s the app command.
3. Added root `.dockerignore` and `docker/.dockerignore` (the root one is used by the current root build context; docker-local file is supplemental/documentary).
4. Reworked root `docker-compose.yml`:
   - Postgres `16.6` image tag.
   - DB health check using `pg_isready`.
   - `depends_on: condition: service_healthy`.
   - Persistent DB volume.
   - DB password supplied through `${DB_PASSWORD:?Set DB_PASSWORD in .env}` rather than baked into image/compose.
   - App read-only filesystem, tmpfs `/tmp`, no-new-privileges, dropped capabilities.
5. Added `.env.example` and expanded `.gitignore` to ignore `.env`, Terraform state, plans, etc.
6. Added this handoff document.

### Task 1 verification preparation (2026-12-11 follow-up)

The candidate confirmed their intended workstation is **Ubuntu**, local Kubernetes is **kind**, and they have **no AWS account**. Keep all required validation local; do not provision AWS resources. Terraform should still model AWS architecture and be validated statically/with `terraform plan` where possible, without applying it.

Additional work completed in the follow-up session:

1. Added executable `scripts/verify-task1.sh`. It checks Docker/Compose prerequisites and `.env`, validates Compose config, builds/starts the stack, waits for `/health`, checks `/ready`, performs a POST and GET round-trip, reports image size and configured user, checks container health, and runs Trivy or Grype if installed. It intentionally leaves the stack running and does not delete the DB volume.
2. Updated README with the Task 1 verification command and a clear explanation that the original image size still needs to be measured by building the original Dockerfile in a Docker-enabled environment.
3. Removed the redundant `docker/.dockerignore`; the root build context uses the root `.dockerignore`.
4. Ran `bash -n scripts/verify-task1.sh`: PASS.
5. Ran `python3 -m compileall -q app`: PASS (syntax compilation only; not unit tests).
6. Ran static assertions for multi-stage build, pinned Python tag, non-root user, health check, Gunicorn, Compose DB health check/dependency, env-sourced password, `.dockerignore`, and DB retry entrypoint: all PASS.

### Important verification status / limitations

- Docker is **not installed** in the current assistant execution environment (`docker: command not found`). Running `./scripts/verify-task1.sh` therefore stopped immediately with `ERROR: required command 'docker' was not found.` Image build, Compose boot, image size, and Trivy/Grype scan have **not** been verified. The candidate must run this script on their Ubuntu workstation.
- `python3 -m pytest -q` was attempted from `app/` but collection failed because `psycopg2` is not installed in this execution environment (`ModuleNotFoundError`). Python syntax compilation passed. Install `app/requirements-dev.txt` on the Ubuntu workstation and rerun pytest; do not claim tests passed until then.
- Existing root-level starter `Dockerfile` is still present and stale. The updated Compose explicitly builds `docker/Dockerfile`. Decide whether to remove root Dockerfile or replace it with a pointer/compatibility Dockerfile to avoid confusion.
- No Terraform, Kubernetes, CI/CD, monitoring, or final README implementation has been completed yet.
- The brief's requested original image size was not measured. Could inspect starter Dockerfile and later build the old image in an environment with Docker, or state the limitation transparently.

## 5. Design choices to keep consistent

Unless the candidate explicitly changes their mind, continue with:

- AWS + Terraform for infrastructure.
- EKS for Kubernetes runtime.
- Helm for packaging (simplifies values for dev/prod).
- GitHub Actions for CI/CD.
- Prometheus + Grafana, likely kube-prometheus-stack for local validation.
- kind for local Kubernetes validation; LocalStack is optional and not necessary to prove EKS/RDS end-to-end.
- AWS Secrets Manager + EKS Pod Identity or IRSA for production secret retrieval; local K8s Secret for kind.
- Terraform modules with `infra/terraform/environments/dev` and `prod`.

Avoid adding unnecessary complexity beyond the 4-hour assessment. Prefer working, lintable artifacts and honest limitations. A real AWS apply is not required.

## 6. Recommended next work sequence

1. **Finish Task 1 verification on the candidate's Ubuntu workstation:** install Docker Engine + Compose v2 and Trivy (or Grype), create `.env` from `.env.example` with a unique local password, run `./scripts/verify-task1.sh`, run `python3 -m pip install -r app/requirements-dev.txt && (cd app && python3 -m pytest -q)`, and share the complete outputs. Record image size, scan findings, and test results. If any command fails, diagnose before moving on. The original image size remains unmeasured; build the original starter Dockerfile in an isolated temporary context if a before/after measurement is required.
2. **Task 3 Helm first:** create chart + dev/prod values. This establishes the deployment target for CI and observability. Include NetworkPolicy, HPA, PDB, probes, service account, topology spread, security context, ingress/TLS notes.
3. **Task 2 Terraform:** root modules for network, EKS, RDS, ECR, IAM/secret access; dev/prod environment roots. Pin provider versions. Avoid secrets in plan/output. Include remote backend example commented or separate.
4. **Task 4 GitHub Actions:** PR quality gates and merge workflow with immutable SHA tag, OIDC, dev smoke test, production environment approval, rollback, concurrency. If no AWS credentials, keep deploy jobs safely gated/documented.
5. **Task 5 monitoring:** app scrape config/service annotations, PrometheusRule, Grafana dashboard JSON, SLO definitions, JSON logging/request ID, runbook, alert test instructions.
6. **README and evidence:** exact commands, assumptions, trade-offs, AI disclosure, validation matrix, screenshots/log evidence, known gaps.
7. **Prepare live session:** explain architecture, trade-offs, Terraform state/locking, EKS networking, probes vs health checks, rolling deployment, HPA/PDB, IAM OIDC, alert/SLO math, rollback.

## 7. Instructions to the next AI assistant

1. Read this file and inspect the actual repository before changing anything.
2. Treat the assessment brief as the requirements source. Keep a checklist and mark an item complete only after verification.
3. Do not fabricate command output, successful tests, image sizes, scans, Terraform plans, cluster deployment, or screenshots.
4. Keep changes small, secure, coherent, and runnable. Explain every important trade-off in README.
5. Do not hardcode real credentials. Keep `.env` and Terraform state out of Git.
6. Prefer asking the candidate before choosing a costly or account-dependent path. Do not deploy to paid AWS resources without explicit permission.
7. When a task is completed, update the **Work completed**, **Verification status**, and **Recommended next work sequence** sections in this file. Record exact commands and their actual results.
8. If creating files or changing architecture, update the repository tree and relevant checklists here.
9. The user wants hands-on help completing the practical task, not merely generic advice. Make progress in the repo and explain commands the user should run locally when local Docker/kind/AWS access is needed.

## 8. Candidate environment and execution constraints

- Workstation: Ubuntu.
- Local Kubernetes: kind.
- AWS account: none.
- Do not assume the assistant execution container is the candidate workstation. Ask the candidate to run local Docker/kind commands and paste outputs when the host runtime is unavailable.
- No paid AWS deployment is authorized or required.

## 9. AI-use disclosure suggestion

The assessment explicitly permits AI assistants but requires disclosure. A truthful README statement can say:

> AI assistance was used to review the assessment requirements, suggest implementation structure, draft configuration and documentation, and troubleshoot. All generated changes were reviewed and should be validated by the candidate. No test, scan, deployment, or cloud result is claimed unless its command output is included as evidence.

Update this statement if the actual use differs.


## 10. Task 2 Terraform implementation session (2026-12-11)

Terraform implementation has been added on branch task-2-terraform under infra/terraform. It contains reusable network, EKS, RDS, ECR, and IRSA modules plus separate dev/prod roots. The dev environment uses one NAT gateway, smaller EKS/RDS sizes, one-day backups, and no RDS deletion protection. Prod uses one NAT gateway per AZ, larger sizes, seven-day backups, Multi-AZ RDS, and deletion protection.

Additional deliverables:
- infra/terraform/README.md — architecture, trade-offs, state/secrets guidance, and commands.
- docs/task-2-terraform.md — Task 2 implementation summary and validation evidence template.
- scripts/validate-task2.sh — formatting, init with backend disabled, validate, TFLint, and Checkov.
- .tflint.hcl — pinned AWS TFLint ruleset.
- Root README links to Task 2 documentation. .gitignore no longer excludes Terraform provider lock files.

Important limitations:
- No Terraform binary, TFLint, or Checkov is available in the assistant execution environment. No Terraform formatting, initialization, validation, lint, security scan, or plan has been run. Do not claim these checks passed.
- No AWS account is available. No plan/apply or AWS resources have been created.
- After local validation, commit both environment .terraform.lock.hcl files generated by terraform init; these lock files are intentionally not ignored.
- Run the validation helper using bash scripts/validate-task2.sh (the file is not marked executable by the GitHub file API).
- The script runs terraform fmt -recursive before fmt -check, then initializes each environment with -backend=false. It does not run plan or apply.
- The S3 backend examples use use_lockfile = true and remain commented until a real encrypted, access-controlled state bucket is prepared.
- Terraform state will contain the generated DB password. Never commit state; configure the encrypted remote backend before any real apply.

Task 2 acceptance checklist remains pending candidate-side execution: terraform fmt -check, terraform validate for both environments, TFLint, and Checkov review. Record actual outputs and document any remaining high-severity Checkov findings before marking complete.

Next step: candidate should fetch branch task-2-terraform, run bash scripts/validate-task2.sh on Ubuntu, share all output, and fix any errors/findings before proceeding to Task 3.


Task 2 version note: Terraform minimum is 1.10.0, AWS provider is pinned to 6.75.0, Random to 3.7.2, TLS to 4.1.0, and EKS Kubernetes defaults to 1.36. These versions were selected against the current AWS EKS support and Terraform Registry listings on 2026-12-11; verify availability during init in the candidate environment.


## 12. Follow-up on EKS module refactor (main)

The official EKS module replacement and documentation updates were committed directly to main at the user's request. The environment root modules no longer declare the TLS provider because OIDC provider creation is handled by the upstream EKS module. Existing environment references to module.eks.cluster_name, cluster_security_group_id, oidc_provider_arn, and oidc_issuer_url are preserved by the wrapper outputs. Run the validation script from the repository root; module initialization will download the pinned upstream EKS module. No Terraform validation or AWS deployment has been performed by the assistant.
