#!/usr/bin/env bash
# Push frontend + backend images to Docker Hub (PRIMARY registry).
# Usage: ./scripts/push-dockerhub.sh [IMAGE_TAG]
# Env:   DOCKERHUB_USERNAME (required), IMAGE_TAG (default: latest)
# Assumes images are already built (see scripts/build-images.sh).
# Never put your Docker Hub password/token in this script or in git.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/push-dockerhub.sh [IMAGE_TAG]

Pushes (Docker Hub is the primary registry):
  ${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}
  ${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}

Environment:
  DOCKERHUB_USERNAME  Docker Hub username (required)
  IMAGE_TAG           Image tag (default: latest; argument overrides env)

You must be logged in first:  docker login -u "$DOCKERHUB_USERNAME"
(use a Docker Hub access token, not your account password).
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

IMAGE_TAG="${1:-${IMAGE_TAG:-latest}}"
: "${DOCKERHUB_USERNAME:?Set DOCKERHUB_USERNAME (your Docker Hub username)}"

# Login check: docker info reports the logged-in username when authenticated.
if ! docker info 2>/dev/null | grep -qi "^ Username:"; then
  echo "ERROR: not logged in to Docker Hub." >&2
  echo "Run: docker login -u \"${DOCKERHUB_USERNAME}\"  (use an access token)" >&2
  exit 1
fi

for svc in frontend backend; do
  image="${DOCKERHUB_USERNAME}/devops-${svc}:${IMAGE_TAG}"
  if ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "ERROR: image not found locally: ${image}" >&2
    echo "Build it first: ./scripts/build-images.sh ${IMAGE_TAG}" >&2
    exit 1
  fi
  echo "Pushing ${image}"
  docker push "$image"
done

echo "Pushed both images to Docker Hub with tag ${IMAGE_TAG}."
