#!/usr/bin/env bash
# Push frontend + backend images to AWS ECR (ALTERNATIVE registry;
# Docker Hub is primary — see scripts/push-dockerhub.sh).
# Usage: ./scripts/push-ecr.sh [IMAGE_TAG]
# Env:   AWS_REGION, AWS_ACCOUNT_ID (required), IMAGE_TAG (default: latest),
#        DOCKERHUB_USERNAME (local source image names, required)
# AWS credentials come from the AWS CLI config / environment — never hard-code.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/push-ecr.sh [IMAGE_TAG]

Tags the locally built Docker Hub-named images and pushes them to ECR
(alternative registry):
  ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-frontend:${IMAGE_TAG}
  ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-backend:${IMAGE_TAG}

Creates the ECR repositories if they do not exist yet.

Environment:
  AWS_REGION          e.g. eu-west-1 (required)
  AWS_ACCOUNT_ID      12-digit AWS account ID (required)
  DOCKERHUB_USERNAME  Username used for the local image names (required)
  IMAGE_TAG           Image tag (default: latest; argument overrides env)
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

IMAGE_TAG="${1:-${IMAGE_TAG:-latest}}"
: "${AWS_REGION:?Set AWS_REGION}"
: "${AWS_ACCOUNT_ID:?Set AWS_ACCOUNT_ID}"
: "${DOCKERHUB_USERNAME:?Set DOCKERHUB_USERNAME (local image name prefix)}"

command -v aws >/dev/null 2>&1 || { echo "ERROR: aws CLI not found" >&2; exit 1; }

REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

echo "Logging in to ECR registry ${REGISTRY}"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

for svc in frontend backend; do
  repo="devops-${svc}"
  src="${DOCKERHUB_USERNAME}/devops-${svc}:${IMAGE_TAG}"
  dst="${REGISTRY}/${repo}:${IMAGE_TAG}"

  if ! aws ecr describe-repositories --region "$AWS_REGION" \
        --repository-names "$repo" >/dev/null 2>&1; then
    echo "Creating ECR repository ${repo}"
    aws ecr create-repository --region "$AWS_REGION" \
      --repository-name "$repo" >/dev/null
  fi

  if ! docker image inspect "$src" >/dev/null 2>&1; then
    echo "ERROR: local image not found: ${src}" >&2
    echo "Build it first: ./scripts/build-images.sh ${IMAGE_TAG}" >&2
    exit 1
  fi

  echo "Tagging ${src} -> ${dst}"
  docker tag "$src" "$dst"
  echo "Pushing ${dst}"
  docker push "$dst"
done

echo "Pushed both images to ECR (${REGISTRY}) with tag ${IMAGE_TAG}."
