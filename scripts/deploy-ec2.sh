#!/usr/bin/env bash
# Deploy to the app EC2 over SSH.
# Usage:
#   ./scripts/deploy-ec2.sh <host> [compose|kubectl] [IMAGE_TAG]
# Env:   SSH_USER (default: ubuntu), SSH_KEY (path to .pem, optional),
#        REMOTE_DIR (default: ~/devops-semester-project),
#        DOCKERHUB_USERNAME, IMAGE_TAG (default: latest)
# No secrets are stored in this script; SSH uses your key/agent.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/deploy-ec2.sh <host> [compose|kubectl] [IMAGE_TAG]

  <host>       App EC2 public IP or hostname (from Terraform outputs)
  mode         compose  = ssh in, docker compose pull + up -d   (default)
               kubectl  = ssh in, update image tags + kubectl rollout
                          (Minikube, namespace devops-app)
  IMAGE_TAG    Image tag to deploy (default: $IMAGE_TAG or latest)

Environment:
  SSH_USER            SSH user (default: ubuntu)
  SSH_KEY             Path to private key .pem (optional; else ssh-agent/default)
  REMOTE_DIR          Repo path on the EC2 (default: ~/devops-semester-project)
  DOCKERHUB_USERNAME  Docker Hub username for image names (kubectl mode)
EOF
}

case "${1:-}" in
  -h|--help|"") usage; [ -n "${1:-}" ] && exit 0 || exit 1 ;;
esac

HOST="$1"
MODE="${2:-compose}"
IMAGE_TAG="${3:-${IMAGE_TAG:-latest}}"
SSH_USER="${SSH_USER:-ubuntu}"
REMOTE_DIR="${REMOTE_DIR:-~/devops-semester-project}"

ssh_opts=(-o StrictHostKeyChecking=accept-new)
[ -n "${SSH_KEY:-}" ] && ssh_opts+=(-i "$SSH_KEY")

case "$MODE" in
  compose)
    echo "Deploying via Docker Compose on ${SSH_USER}@${HOST} (tag ${IMAGE_TAG})"
    # shellcheck disable=SC2029  # variables intentionally expand locally
    ssh "${ssh_opts[@]}" "${SSH_USER}@${HOST}" \
      "cd ${REMOTE_DIR} && IMAGE_TAG=${IMAGE_TAG} docker compose pull && IMAGE_TAG=${IMAGE_TAG} docker compose up -d && docker compose ps"
    ;;
  kubectl)
    : "${DOCKERHUB_USERNAME:?Set DOCKERHUB_USERNAME for kubectl mode}"
    echo "Deploying via kubectl/Minikube on ${SSH_USER}@${HOST} (tag ${IMAGE_TAG})"
    # shellcheck disable=SC2029
    ssh "${ssh_opts[@]}" "${SSH_USER}@${HOST}" \
      "kubectl -n devops-app set image deployment/frontend frontend=${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG} && kubectl -n devops-app set image deployment/backend backend=${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG} && kubectl -n devops-app rollout status deployment/frontend && kubectl -n devops-app rollout status deployment/backend && kubectl -n devops-app get pods,svc"
    ;;
  *)
    echo "ERROR: unknown mode '${MODE}' (expected: compose or kubectl)" >&2
    usage >&2
    exit 1
    ;;
esac

echo "Deploy finished. Verify: curl http://${HOST}:30080 (kubectl) or :8080 (compose)"
