# Assessment acceptance criteria and evidence

This document maps the **DevOps Practical Assessment – Candidate Brief** to the implementation currently committed on `main`. Statuses reflect evidence actually supplied by the candidate or present in repository validation records; an implementation existing in Git is not, by itself, proof that it passed a runtime test.

## Status summary

| Task | Status | Summary |
|---|---|---|
| 1. Containerization | **Partially met** | Image is 138.24 MB and functional smoke tests passed. Trivy reports 2 CRITICAL and 85 HIGH OS-package findings; these are documented, not fixed. Original starter-image size was not measured. |
| 2. Infrastructure as Code | **Locally validated; cloud plan not run** | Terraform formatting, validation, TFLint and Checkov results are recorded. No AWS account is available; no plan/apply or cloud deployment is claimed. |
| 3. Kubernetes | **Locally validated** | Helm lint, kubeconform, server dry-run, local kind deployment, API/database resilience, rolling-restart, three-node scheduling/worker-drain and HPA scale-up/scale-down tests passed. Production integrations remain unverified. |
| 4. CI/CD | **Implemented; local CD configured, not tested** | Hosted PR/main validation runs Python, Terraform, Helm/Kubernetes and image checks. A main-branch deployment job is configured for a self-hosted runner on the local Kind host; it builds and loads the image, deploys with Helm, runs health/readiness smoke checks and attempts rollback on failure. Runner registration/prerequisites are pending. GHCR publishing is not configured after the previous registry permission denial. |
| 5. Observability | **Pending** | Prometheus/Grafana deployment, SLOs, alert rules, dashboard, structured logging and runbook not yet implemented/validated. |

---

## Task 1 — Containerization

### Requirements and evidence

| Brief requirement | Status | Evidence / notes |
|---|---|---|
| Multi-stage build with slim or distroless runtime | **Implemented** | `docker/Dockerfile`; multi-stage Python slim build. |
| Run as non-root | **Verified** | Runtime UID/GID 10001. |
| No hardcoded secrets; configuration from environment | **Implemented** | Compose requires `DB_PASSWORD` from local environment; credentials are not baked into the image. |
| Add `.dockerignore` and cache dependencies | **Implemented** | Root `.dockerignore`; dependency installation is separated from application source copy. |
| Pin base image version | **Implemented** | Dockerfile uses a versioned Python slim Bookworm base tag. |
| Health check or explain Kubernetes probes | **Implemented** | Docker health check and Kubernetes probes are configured. |
| Compose waits for database readiness; first POST succeeds | **Verified** | PostgreSQL health check and `depends_on: condition: service_healthy`; local API health and order-creation smoke tests passed. |
| Report before/after image size and scan | **Partially met** | Final image measured at **138.24 MB**. Original starter image was not measured, so no size reduction is claimed. Trivy 0.77.0 found **85 HIGH and 2 CRITICAL** OS-package findings; Python dependency scan had zero findings. |

### Task 1 acceptance criteria

- [x] `docker compose up` starts the services and `POST /orders` succeeds — candidate-reported local verification passed.
- [x] Final image is under 150 MB — **138.24 MB**.
- [ ] No critical vulnerabilities, or each remaining one is explained — **not fully satisfied**. The two CRITICAL and 85 HIGH OS-package findings are disclosed in [Task 1 verification report](docs/task-1-containerization.md); remediation remains outstanding. Do not describe the image as vulnerability-free.

**Evidence:** [Task 1 verification report](docs/task-1-containerization.md), [Dockerfile](docker/Dockerfile), [verification script](scripts/verify-task1.sh).

---

## Task 2 — Infrastructure as Code

### Requirements and evidence

| Brief requirement | Status | Evidence / notes |
|---|---|---|
| VPC across two AZs, public/private subnets and NAT; explain dev NAT cost | **Implemented** | Reusable network module; dev uses one NAT gateway, prod uses one per AZ. |
| EKS (or justified ECS Fargate), worker nodes private | **Implemented** | EKS module wrapper and private worker networking are configured. No AWS cluster was created. |
| Private RDS PostgreSQL, cluster-only access, encryption and backups | **Implemented** | RDS module configures private access, encryption, security-group restriction and automated backups. Not verified against live AWS. |
| ECR scan-on-push and lifecycle policy | **Implemented** | ECR module includes scan-on-push and lifecycle configuration. |
| Generated DB password stored in Secrets Manager/SSM; not in outputs/vars | **Implemented** | Generated with `random_password`, stored in Secrets Manager; not exposed through outputs or tfvars. Terraform state remains sensitive and must be protected. |
| Reusable modules and separate dev/prod environments with different sizes | **Implemented** | `infra/terraform/modules` and separate environment roots. |
| Remote backend and state locking | **Implemented as documented configuration** | S3 backend examples with native lockfile are commented for local validation until a secured bucket exists. |
| Least-privilege IAM for app secret access | **Implemented** | IRSA trust scoped to the `shoplite:orders-api` service account; policy scoped to the environment's DB secret ARN. |
| Consistent project/env/owner tags | **Implemented** | Common tags configured in Terraform. |

### Task 2 acceptance criteria

- [x] `terraform fmt -check` — candidate-reported pass.
- [x] `terraform validate` for dev and prod — candidate-reported success for both environments.
- [x] `tflint` — candidate-reported no issues.
- [x] tfsec/Checkov findings — Checkov result: **161 passed, 0 failed, 18 skipped**, across 44 checked-in Terraform files. Skipped checks are documented exceptions, not passes. Checkov warned that external modules were not downloaded, so their internals were not covered by this scan.
- [x] Provider and module versions pinned — exact provider and EKS module versions are documented in the Terraform report.
- [ ] Clean Terraform plan against LocalStack or sandbox — **not run**; no AWS account is available and no LocalStack plan is claimed.

**Evidence:** [Terraform implementation and validation report](docs/task-2-terraform.md), [Terraform README](infra/terraform/README.md), [validation script](scripts/validate-task2.sh).

---

## Task 3 — Kubernetes deployment

### Requirements and evidence

| Brief requirement | Status | Evidence / notes |
|---|---|---|
| Helm chart or Kustomize base with dev/prod configuration; works on kind/minikube | **Verified locally** | Helm chart deployed successfully to local kind using dev values; prod manifests were rendered and server-side dry-run accepted. |
| At least two prod replicas and zero-downtime rolling strategy | **Configured; rollout tested on dev** | Prod values configure two replicas; Deployment uses `maxUnavailable: 0`. Rolling-restart continuity was tested against the local dev deployment, not a live prod deployment. |
| Liveness, readiness and startup probes | **Verified locally** | Probes use `/health` and `/ready`; database outage caused readiness to fail while liveness stayed healthy. |
| CPU/memory requests and limits with rationale | **Implemented** | Requests/limits are defined in chart values; see chart README. |
| CPU HPA min 2 / max 6 | **Configured and locally load-tested** | HPA uses autoscaling/v2 and CPU target. On a separate three-node Kind cluster, a temporary test override (min 2 / max 5 / target 50%) scaled from 2 to 5 at 203% CPU, then automatically returned to 2 at 3% CPU after load stopped. Production values retain their configured min/max. |
| PodDisruptionBudget | **Implemented** | PDB rendered and accepted by API server. |
| ConfigMap; production AWS Secrets Manager integration described | **Implemented/documented** | ConfigMap holds non-secret settings; local Kubernetes Secret used for kind; production external secret integration is documented, not deployed. |
| Hardened security context | **Implemented** | Non-root, read-only root filesystem, no privilege escalation, dropped capabilities and RuntimeDefault seccomp. |
| Service and Ingress with TLS configured/documented | **Implemented/configured** | Service and optional Ingress rendered; production TLS secret/controller must be provisioned separately. |
| NetworkPolicy restricts ingress/egress | **Implemented** | NetworkPolicy rendered and accepted; production RDS destination CIDR restriction still needs environment-specific narrowing or AWS security-group enforcement. |
| Dedicated ServiceAccount; spread across nodes/zones | **Locally verified across workers** | Dedicated ServiceAccount and hostname topology spread are configured. In a separate three-node Kind cluster, two API replicas were observed on separate workers; draining one worker caused its API pod to be rescheduled on the remaining worker and the Deployment returned to 2/2 available. |

### Task 3 acceptance criteria

- [x] Helm lint — dev and prod each reported 0 chart failures.
- [x] kubeconform — strict validation: **dev 8 valid / 0 invalid / 0 errors; prod 8 valid / 0 invalid / 0 errors**.
- [x] Rolling restart causes no failed requests during a simple load loop — **60 successful health requests, 0 failures** while the dev Deployment was restarted; rollout completed successfully.
- [x] Database outage makes the API unready and recovery works — scaling local PostgreSQL to zero caused `/ready` to return 503 and the API pod to become unready; restoring PostgreSQL returned `/ready` to 200.
- [x] Multi-node scheduling and worker-drain recovery — a separate three-node Kind cluster (one control plane, two workers) showed API replicas on both workers. Draining one worker rescheduled its API pod to the remaining worker; the Deployment returned to 2/2 available and PostgreSQL remained running.
- [x] HPA load test — Metrics Server reported metrics successfully. With a local test override of min 2 / max 5 / CPU target 50%, HPA scaled from 2 to 5 when CPU reached 203%, then automatically scaled back to 2 after load stopped and CPU fell to 3%.

Additional local evidence: dev API `/health` 200, `/ready` 200, `POST /orders` 201, `GET /orders` 200 and `/metrics` exposed Prometheus metrics. The order persisted after PostgreSQL StatefulSet pod restart. Dev and prod rendered manifests were accepted by Kubernetes server-side dry-run. No production deployment was performed.

**Evidence:** [Kubernetes validation report](docs/task-3-kubernetes.md), [Helm chart](k8s/orders-api/README.md).

---

## Task 4 — CI/CD pipeline

The brief requires the following. These items are **pending** until the workflow is implemented and its runs are evidenced.

### Pull request workflow

- [ ] Lint and run unit tests.
- [ ] Build and scan the image; fail on critical findings.
- [ ] Run Terraform checks and security scan; make plan output visible to reviewers.
- [ ] Validate Kubernetes manifests.

### Merge-to-main workflow

- [ ] Build the image once, tag it immutably and push it to a registry.
- [ ] Deploy automatically to dev and run a smoke test.
- [ ] Promote the same image to prod behind manual approval.
- [ ] Automatically roll back if production deployment or smoke test fails.

### Pipeline expectations

- [ ] No long-lived cloud credentials; use OIDC or an equivalently secure short-lived identity mechanism.
- [ ] PR pipeline completes in under 10 minutes; record actual duration.
- [ ] Concurrency prevents overlapping deployments to the same environment.
- [ ] Third-party actions are pinned to immutable commit SHAs.
- [ ] If using GitOps instead, document promotion and rollback.

**Constraint:** The candidate has no AWS account. Cloud deployment jobs may be safely gated or documented/stubbed, as explicitly permitted by the brief. Do not claim a real registry push or AWS deployment without evidence.

---

## Task 4 — CI/CD

- [x] GitHub Actions workflow added for pull requests and pushes to main.
- [x] Python Ruff lint and pytest unit tests included.
- [x] Terraform fmt, validate, TFLint and Checkov included.
- [x] Helm lint/template and strict kubeconform validation included for dev/prod.
- [x] Image built and scanned with a commit-SHA tag in the hosted CI job; the local deploy job rebuilds the same commit on the self-hosted Kind runner.
- [ ] Registry push — not currently implemented; prior GHCR push failed with a registry permission denial, so the current local deployment path loads the image directly into Kind.
- [ ] Critical-vulnerability blocking gate — intentionally report-only; two known Critical OS-package findings remain.
- [ ] Terraform plan artifact — not generated; AWS/LocalStack plan environment is unavailable.
- [x] Local Kind deployment, rollout wait, health/readiness smoke checks and Helm rollback-on-failure are configured for a self-hosted runner; runner registration and execution are pending.
- [ ] Production deployment — approval-gated hand-off only; no production cluster is configured.
- [ ] Final GitHub Actions run — not run after the local CD workflow changes.

**Evidence:** [Task 4 CI/CD report](docs/task-4-cicd.md), [CI workflow](.github/workflows/ci.yml), [production promotion workflow](.github/workflows/promote-production.yml).

---

## Task 5 — Observability

The application exposes `/metrics`, but that endpoint alone does not satisfy the monitoring task. The following remain **pending** until implemented and validated.

- [ ] Deploy Prometheus and Grafana (for example, kube-prometheus-stack) and scrape the application's `/metrics` endpoint.
- [ ] Define availability and latency SLOs and explain their targets.
- [ ] Add alerts for high error rate, high latency, crash-looping pods and fast SLO error-budget burn. Each alert must include severity and a runbook link.
- [ ] Commit Grafana dashboard JSON showing traffic, errors, latency, saturation and pod restarts.
- [ ] Configure structured JSON application logs with a request ID; document the central log-store path.
- [ ] Write a high-error-rate runbook covering meaning, initial checks and mitigation.

### Task 5 acceptance criteria

- [ ] Alert rules pass `promtool check rules`.
- [ ] Demonstrate an alert firing by generating errors; commit screenshot or recording evidence.
- [ ] Show that brief harmless spikes do not trigger paging (for example, through a suitable pending duration and/or multi-window burn-rate logic).

---

## Submission and live-session checklist

These are final submission requirements from the brief, separate from the five technical tasks.

- [ ] Push all final work to a **private** Git repository and share access with the panel, or provide a ZIP including the `.git` folder. Repository visibility and panel access must be confirmed by the candidate.
- [ ] Keep a clean commit history with meaningful messages.
- [ ] Confirm no secrets, credentials or Terraform state files are committed. Run a repository secret scan before submission.
- [ ] README explains how to run each part, design decisions/trade-offs, tool substitutions, AI use and what would be done with more time.
- [ ] Include evidence that the solution works: CI logs, screenshots or a short recording.
- [ ] Prepare the 90-minute live session: 15-minute walkthrough, 45-minute live troubleshooting and 30-minute system design discussion.

## Known constraints and honest disclosures

1. No AWS account is available; Terraform has not been applied and cloud resources have not been created.
2. Task 1 image scan still has 2 CRITICAL and 85 HIGH OS-package findings. The report discloses this gap; remediation is not complete.
3. Original starter image size was not measured, so no before/after image-size reduction is claimed.
4. Task 2 Checkov skipped 18 checks and did not scan downloaded external-module internals. Review these limitations before final submission.
5. Task 3 was validated on local Kind clusters, including a separate three-node cluster for worker scheduling, drain recovery and HPA load testing. Production ingress/TLS and production external-secret integration were not exercised.
6. Tasks 4 and 5 remain to be implemented and verified.

**Submission rule:** Update this matrix only when new implementation or test evidence exists. A configured resource, a rendered manifest or a documented command must not be marked as a successful runtime test unless it was actually run and its result recorded.
