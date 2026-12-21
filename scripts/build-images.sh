#!/usr/bin/env bash
# Build frontend + backend Docker images (Docker Hub naming, primary registry).
# Usage: ./scripts/build-images.sh [IMAGE_TAG]
# Env:   DOCKERHUB_USERNAME (required), IMAGE_TAG (default: latest)
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/build-images.sh [IMAGE_TAG]

Builds:
  ${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}
  ${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}

Environment:
  DOCKERHUB_USERNAME  Docker Hub username (required; placeholder in .env.example)
  IMAGE_TAG           Image tag (default: latest; argument overrides env)
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

IMAGE_TAG="${1:-${IMAGE_TAG:-latest}}"
: "${DOCKERHUB_USERNAME:?Set DOCKERHUB_USERNAME (your Docker Hub username)}"

cd "$(dirname "$0")/.."

echo "Building ${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}"
docker build -t "${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}" ./frontend

echo "Building ${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}"
docker build -t "${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}" ./backend

echo "Done:"
docker images --format '{{.Repository}}:{{.Tag}}' \
  | grep -E "^${DOCKERHUB_USERNAME}/devops-(frontend|backend):${IMAGE_TAG}$" || true
