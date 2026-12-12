# Task 3 — Kubernetes deployment

## Implementation

The application is packaged as a Helm chart in `k8s/orders-api`, with separate development and production values files.

Implemented resources and controls:

- Deployment with configurable replicas and zero-unavailable rolling updates.
- Startup and liveness probes on `/health`; readiness probe on `/ready`.
- CPU and memory requests/limits.
- CPU-based HPA (2–6 replicas by default; disabled in dev).
- PodDisruptionBudget.
- ConfigMap for non-secret settings; DB password is read from a pre-created Secret.
- Non-root UID/GID 10001, read-only root filesystem, no privilege escalation, all capabilities dropped, RuntimeDefault seccomp, writable temporary volume.
- ClusterIP Service and optional Ingress with TLS configuration.
- NetworkPolicy for same-namespace application ingress, optional ingress-controller ingress, DNS, and PostgreSQL egress.
- Dedicated ServiceAccount with token automount disabled by default.
- Pod topology spread across nodes.
- Optional local PostgreSQL StatefulSet for kind; disabled in production values, where the database is external RDS.

## Local kind validation

The chart was validated on the candidate's Ubuntu workstation using Helm 3.18.0 and a local Kind cluster (`my-cluster`, Kubernetes server v1.37.0-rc.1). The checks and outcomes recorded below are actual candidate-provided terminal results.

```bash
docker build -f docker/Dockerfile -t shoplite/orders-api:local .
kind load docker-image shoplite/orders-api:local --name my-cluster
kubectl create namespace shoplite --dry-run=client -o yaml | kubectl apply -f -
kubectl -n shoplite create secret generic orders-api-db \
  --from-literal=DB_PASSWORD='local-only-change-me' \
  --dry-run=client -o yaml | kubectl apply -f -
helm lint k8s/orders-api -f k8s/orders-api/values-dev.yaml
helm template orders-api k8s/orders-api -n shoplite -f k8s/orders-api/values-dev.yaml
helm upgrade --install orders-api k8s/orders-api -n shoplite -f k8s/orders-api/values-dev.yaml
kubectl -n shoplite rollout status deployment/orders-api-orders-api --timeout=180s
kubectl -n shoplite get pods,svc,pvc
```

Validate rendered Kubernetes resources with kubeconform:

```bash
helm template orders-api k8s/orders-api -n shoplite -f k8s/orders-api/values-dev.yaml \
  | kubeconform -strict -summary
helm template orders-api k8s/orders-api -n shoplite -f k8s/orders-api/values-prod.yaml \
  | kubeconform -strict -summary
```

The production values intentionally contain a placeholder private RDS hostname. Replace it with the Terraform output before a real production deployment. The chart does not create production credentials.

## Recorded local validation results

- `helm lint` with both `values-dev.yaml` and `values-prod.yaml`: passed; 0 charts failed. Helm printed only the informational recommendation that `Chart.yaml` include an icon.
- `helm template` for dev and prod: both rendered successfully (approximately 7.9 KB and 7.4 KB respectively).
- `kubectl apply --dry-run=server` for both rendered manifests: accepted by the Kubernetes API server. Dev resources included the local PostgreSQL StatefulSet; production rendered without it and included HPA and Ingress.
- Local image loaded into Kind and dev Helm release installed. API and PostgreSQL pods reached `1/1 Running`; the PostgreSQL PVC was provisioned using the default `standard` local-path StorageClass.
- API smoke tests: `/health` 200, `/ready` 200, `POST /orders` 201, `GET /orders` 200 and returned the created order, and `/metrics` exposed request counters and latency histograms.
- Database failure test: scaling PostgreSQL to zero caused `/ready` to return 503 while `/health` remained 200; the API pod became `0/1 Ready`. Scaling PostgreSQL back to one restored `/ready` to 200.
- Persistence check after PostgreSQL restart: `GET /orders` returned the previously created order (`id: 1`, item `book`, quantity `2`), confirming the data persisted across the StatefulSet pod restart.
- `kubeconform v0.8.0 -strict -summary` against both rendered environments: dev **8 valid, 0 invalid, 0 errors**; prod **8 valid, 0 invalid, 0 errors**.
- Rolling-restart availability test: a temporary in-cluster curl pod sent 60 requests to the API `/health` endpoint while the Deployment was restarted. Result: **60 successful requests, 0 failed requests**. The rollout completed successfully and the replacement API pod was `1/1 Running`; the Deployment was `1/1 Available`.

No production deployment was performed. Multi-node topology spreading was not tested because the local Kind cluster has only one node.

## Smoke test and resilience checks

```bash
kubectl -n shoplite port-forward svc/orders-api-orders-api 8080:8080
curl -f http://127.0.0.1:8080/health
curl -f http://127.0.0.1:8080/ready
curl -i -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"item":"book","quantity":2}'
```

For rolling-restart testing, run a repeated curl loop in one terminal while executing `kubectl -n shoplite rollout restart deployment/orders-api-orders-api` in another. Record any non-2xx responses. To test database readiness, temporarily scale the local PostgreSQL StatefulSet to zero, confirm the API readiness endpoint returns 503 and the API pods become unready, then restore PostgreSQL and confirm recovery. Do not perform these disruptive tests against production.

## Design notes and limitations

- HPA requires metrics-server; kind clusters do not always include it by default.
- Ingress requires an ingress controller. The example production values assume NGINX Ingress in namespace `ingress-nginx`; TLS Secret `orders-api-tls` must be provisioned separately.
- The local PostgreSQL StatefulSet and manually created Secret are for local testing only.
- Pod topology spreading is configured by hostname. A single-node kind cluster cannot demonstrate multi-node distribution.
- Production egress is restricted to TCP/5432, but NetworkPolicy cannot express a dynamic RDS endpoint. Add destination CIDR selectors once the RDS subnet CIDRs are known, or enforce the restriction with AWS security groups (already defined in Terraform).
- A single-node Kind cluster cannot demonstrate multi-node topology spreading. This remains an unverified behavior.
