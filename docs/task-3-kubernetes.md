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

The chart has been committed, but the candidate must run the following commands on the Ubuntu workstation and record actual output before marking Task 3 verified.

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
- Chart lint, kubeconform, rollout, load-loop, and database-failure tests remain pending candidate execution.
