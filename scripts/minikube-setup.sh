#!/usr/bin/env bash
# Start Minikube, build/load images, apply k8s/ (+ monitoring), print URLs.
# Usage: ./scripts/minikube-setup.sh [--registry] [IMAGE_TAG]
#   default     build images inside Minikube's Docker daemon
#   --registry  skip local build; cluster pulls published images
#               (Docker Hub primary) — set DOCKERHUB_USERNAME / IMAGE_TAG
# Env: DOCKERHUB_USERNAME (default: local), IMAGE_TAG (default: latest)
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/minikube-setup.sh [--registry] [IMAGE_TAG]

  (no flag)    Build frontend/backend images inside Minikube's Docker daemon
  --registry   Do not build; use published registry images instead
               (Docker Hub primary: ${DOCKERHUB_USERNAME}/devops-*)

Applies: kubectl apply -k k8s/   (app ns devops-app + monitoring ns monitoring)
Prints:  frontend :30080, Grafana :30300, Prometheus :30900 URLs

Environment:
  DOCKERHUB_USERNAME  Image name prefix (default: local)
  IMAGE_TAG           Image tag (default: latest)
EOF
}

USE_REGISTRY=0
IMAGE_TAG="${IMAGE_TAG:-latest}"
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    --registry) USE_REGISTRY=1 ;;
    *) IMAGE_TAG="$arg" ;;
  esac
done
export IMAGE_TAG
DOCKERHUB_USERNAME="${DOCKERHUB_USERNAME:-local}"
export DOCKERHUB_USERNAME

command -v minikube >/dev/null 2>&1 || { echo "ERROR: minikube not found" >&2; exit 1; }
command -v kubectl  >/dev/null 2>&1 || { echo "ERROR: kubectl not found" >&2; exit 1; }

cd "$(dirname "$0")/.."

echo "Starting Minikube (if not already running)..."
minikube status >/dev/null 2>&1 || minikube start

echo "Enabling metrics-server (required for the HPA)..."
minikube addons enable metrics-server

if [ "$USE_REGISTRY" -eq 0 ]; then
  echo "Building images inside Minikube's Docker daemon..."
  eval "$(minikube docker-env)"
  ./scripts/build-images.sh "$IMAGE_TAG"
else
  echo "Using published registry images (${DOCKERHUB_USERNAME}/devops-*:${IMAGE_TAG}); skipping local build."
fi

echo "Applying Kubernetes manifests (app + monitoring)..."
kubectl apply -k k8s/

echo "Waiting for app deployments to roll out..."
kubectl -n devops-app rollout status deployment/backend --timeout=180s || true
kubectl -n devops-app rollout status deployment/frontend --timeout=180s || true

echo
kubectl -n devops-app get pods,svc,hpa || true
echo
kubectl -n monitoring get pods,svc || true

IP="$(minikube ip)"
cat <<EOF

URLs:
  Frontend:   http://${IP}:30080   (demo login: demo@example.com / demo1234)
  Grafana:    http://${IP}:30300
  Prometheus: http://${IP}:30900
EOF
