# orders-api Helm chart

## Environments

- kind/dev: local PostgreSQL is enabled, one API replica, HPA disabled.
- production: local PostgreSQL is disabled, two minimum API replicas, HPA 2–6, PDB, and TLS-enabled Ingress. Set `config.dbHost` to the private RDS endpoint and create the referenced Kubernetes Secret through the approved secret-delivery mechanism.

The chart deliberately does not create an application password Secret. This prevents credentials from being stored in Helm values or Git. For kind only, create a disposable local password Secret before installing.

## Build and deploy to kind

From the repository root:

```bash
docker build -f docker/Dockerfile -t shoplite/orders-api:local .
kind load docker-image shoplite/orders-api:local --name my-cluster
kubectl create namespace shoplite --dry-run=client -o yaml | kubectl apply -f -
kubectl -n shoplite create secret generic orders-api-db \
  --from-literal=DB_PASSWORD='local-only-change-me' \
  --dry-run=client -o yaml | kubectl apply -f -
helm lint k8s/orders-api -f k8s/orders-api/values-dev.yaml
helm upgrade --install orders-api k8s/orders-api \
  --namespace shoplite \
  -f k8s/orders-api/values-dev.yaml \
  --set image.repository=shoplite/orders-api \
  --set image.tag=local
kubectl -n shoplite rollout status deployment/orders-api-orders-api --timeout=180s
kubectl -n shoplite get pods,svc,pvc
```

Port-forward and smoke-test:

```bash
kubectl -n shoplite port-forward svc/orders-api-orders-api 8080:8080
curl -f http://127.0.0.1:8080/health
curl -f http://127.0.0.1:8080/ready
curl -i -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"item":"book","quantity":2}'
```

## Production secret integration

The production Secret name/key are configurable with `secret.name` and `secret.passwordKey`. In AWS, use EKS Pod Identity or IRSA with the Secrets Store CSI Driver / External Secrets integration to retrieve the database password from Secrets Manager. Do not put the RDS password in `values-prod.yaml`, a Helm command line, or Git. Terraform grants the workload identity access only to its own secret.

For TLS, provision the `orders-api-tls` Secret using cert-manager or your organization’s certificate process, or use an AWS Load Balancer Controller with ACM and document the controller-specific TLS configuration. The example Ingress assumes an installed NGINX Ingress Controller.

## Resource sizing

Dev requests 50m CPU / 96Mi memory and limits 300m / 192Mi to keep the kind footprint small. Production requests 250m / 256Mi and limits 1 CPU / 512Mi to provide initial scheduling guarantees and bounded resource use. These are starting estimates; tune them using measured p95 latency, CPU/memory usage, and load testing.

## Security and availability notes

- API runs as UID/GID 10001, with read-only root filesystem, no privilege escalation, dropped capabilities, and RuntimeDefault seccomp.
- A writable `/tmp` emptyDir is mounted for runtime temporary files.
- Startup/liveness use `/health`; readiness uses `/ready`, so database failures remove pods from Service endpoints.
- RollingUpdate uses maxSurge 1 / maxUnavailable 0. HPA requires metrics-server.
- NetworkPolicy restricts same-namespace ingress, DNS, and PostgreSQL egress. Production egress to RDS is limited to TCP/5432; enforce destination CIDR restrictions in the cluster/network layer when the RDS subnet ranges are known.
- Pod topology spreading uses hostname. A single-node kind cluster cannot demonstrate cross-node spreading; production EKS should provide multiple worker nodes across AZs.
- The local PostgreSQL StatefulSet and local Secret are for kind testing only, not production.
