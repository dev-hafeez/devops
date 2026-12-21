# Kubernetes manifests

Task-manager app on Kubernetes (Minikube on the app/CI EC2, or any cluster).
Monitoring lives in a **separate `monitoring` namespace**, independent of the
app and of CI/CD.

| Component  | Namespace   | Service type | Ports                    |
|------------|-------------|--------------|--------------------------|
| frontend   | `devops-app`| NodePort     | 8080 → nodePort **30080**|
| backend    | `devops-app`| ClusterIP    | 4000 (internal only)     |
| db (PostgreSQL 16.4) | `devops-app` | ClusterIP | 5432 (internal only) |
| Prometheus | `monitoring`| NodePort     | 9090 → nodePort **30900**|
| Grafana    | `monitoring`| NodePort     | 3000 → nodePort **30300**|

Images are placeholders — `your-dockerhub-username/devops-frontend:latest` and
`your-dockerhub-username/devops-backend:latest`. Replace the username once in
the `images:` transformer in `kustomization.yaml` (or with
`kustomize edit set image ...` in CI).

## Prerequisites

- A running cluster (`minikube start --driver=docker` — see
  `scripts/minikube-setup.sh`, or the Ansible `minikube` role).
- metrics-server for the HPAs: `minikube addons enable metrics-server`
- Images pushed to Docker Hub (or loaded into Minikube with
  `minikube image load ...`).

## Apply order

```bash
# 1. Secret first (pods wait in CreateContainerConfigError until it exists).
#    Copy the example, replace CHANGE_ME values, never commit secret.yaml:
cp k8s/secret.example.yaml k8s/secret.yaml   # edit placeholders
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/secret.yaml

# 2. App (namespace, configmap, PVC, db, backend, frontend, HPAs):
kubectl apply -k k8s/

# 3. Monitoring (separate namespace):
kubectl apply -k k8s/monitoring/

# 4. Watch everything come up:
kubectl get pods -n devops-app -w
kubectl get pods -n monitoring
kubectl rollout status deployment/backend -n devops-app
```

Kustomize applies resources in dependency-friendly order (Namespace →
ConfigMap/PVC → Deployments → Services → HPA), so a single
`kubectl apply -k k8s/` after creating the secret is enough.

## Accessing the app

```bash
# Minikube (local or on EC2 via SSH tunnel):
minikube service frontend -n devops-app --url
# On the EC2 host directly (NodePort is opened in the security group):
#   http://<app-ec2-public-ip>:30080
# Prometheus: http://<host>:30900   Grafana: http://<host>:30300
# (Grafana login: admin / the GF_SECURITY_ADMIN_PASSWORD you set.)

# Port-forward alternative (no NodePort exposure needed):
kubectl port-forward -n devops-app svc/frontend 8080:8080
kubectl port-forward -n monitoring svc/grafana 3000:3000
```

Demo login: `demo@example.com` / `demo1234` (from ConfigMap/Secret).

## Scaling demo

```bash
# Manual scaling:
kubectl scale deployment/backend -n devops-app --replicas=4
kubectl get pods -n devops-app -l app.kubernetes.io/name=backend
kubectl scale deployment/backend -n devops-app --replicas=2

# Autoscaling (HPA: CPU 70%, min 2, max 5 — needs metrics-server):
kubectl get hpa -n devops-app -w
# Generate load, then watch replicas grow:
kubectl run load-gen --rm -it --restart=Never --image=busybox:1.36 -- \
  sh -c 'while true; do wget -q -O- http://backend.devops-app:4000/health; done'
```

## Self-healing demo

```bash
# Delete a backend pod; the Deployment immediately recreates it:
kubectl get pods -n devops-app
kubectl delete pod -n devops-app -l app.kubernetes.io/name=backend --field-selector=status.phase=Running
# (or delete one pod by name) then:
kubectl get pods -n devops-app -w
```

The database uses a 1Gi PVC with `Recreate` strategy, so its data survives
pod restarts (but not `kubectl delete pvc` / `minikube delete`).

## Useful commands

```bash
kubectl logs -n devops-app deployment/backend -f
kubectl describe pod -n devops-app -l app.kubernetes.io/name=backend
kubectl exec -n devops-app deployment/db -- pg_isready -U taskuser -d taskdb
kubectl kustomize k8s/            # render manifests without applying
kubectl delete -k k8s/monitoring/ # tear down monitoring
kubectl delete -k k8s/            # tear down app (PVC is deleted too)
```

## Notes

- Backend is ClusterIP-only: the frontend proxies `/api` to `backend:4000`
  inside the cluster. Prometheus scrapes
  `backend.devops-app.svc.cluster.local:4000/metrics` cross-namespace.
- `DATABASE_URL` is assembled in the backend Deployment as
  `postgres://taskuser:$(POSTGRES_PASSWORD)@db:5432/taskdb`, so the password
  only ever lives in the Secret.
- Alert rules (`AppDown`, `HighCpuUsage`) are embedded in
  `monitoring/prometheus-configmap.yaml`.
