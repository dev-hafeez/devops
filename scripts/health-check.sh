#!/usr/bin/env bash
# Curl the health/landing URLs of every stack and report OK / FAIL.
# Usage: ./scripts/health-check.sh [host]
#   host defaults to localhost; pass an EC2/Minikube IP to check remotely.
# Env overrides (full URLs): FRONTEND_URL BACKEND_URL PROMETHEUS_URL
#                            GRAFANA_URL SONAR_URL JENKINS_URL
# Exit code is non-zero if any checked service fails. Services you are not
# running (e.g. Jenkins locally) will report FAIL — that is expected; check
# the lines for the stacks you actually started.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/health-check.sh [host]

Checks (defaults, host=localhost):
  frontend    http://<host>:8080/          (Minikube: use FRONTEND_URL=...:30080)
  backend     http://<host>:4000/health
  prometheus  http://<host>:9090/-/healthy
  grafana     http://<host>:3000/api/health
  sonarqube   http://<host>:9000/api/system/status
  jenkins     http://<host>:8081/login

Environment overrides: FRONTEND_URL BACKEND_URL PROMETHEUS_URL
                       GRAFANA_URL SONAR_URL JENKINS_URL
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

HOST="${1:-localhost}"
FRONTEND_URL="${FRONTEND_URL:-http://${HOST}:8080/}"
BACKEND_URL="${BACKEND_URL:-http://${HOST}:4000/health}"
PROMETHEUS_URL="${PROMETHEUS_URL:-http://${HOST}:9090/-/healthy}"
GRAFANA_URL="${GRAFANA_URL:-http://${HOST}:3000/api/health}"
SONAR_URL="${SONAR_URL:-http://${HOST}:9000/api/system/status}"
JENKINS_URL="${JENKINS_URL:-http://${HOST}:8081/login}"

failures=0
check() {  # check <name> <url>
  local name="$1" url="$2" code
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url" || echo 000)"
  if [ "$code" -ge 200 ] && [ "$code" -lt 400 ]; then
    printf 'OK    %-12s %s (HTTP %s)\n' "$name" "$url" "$code"
  else
    printf 'FAIL  %-12s %s (HTTP %s)\n' "$name" "$url" "$code"
    failures=$((failures+1))
  fi
}

check frontend   "$FRONTEND_URL"
check backend    "$BACKEND_URL"
check prometheus "$PROMETHEUS_URL"
check grafana    "$GRAFANA_URL"
check sonarqube  "$SONAR_URL"
check jenkins    "$JENKINS_URL"

if [ "$failures" -ne 0 ]; then
  echo "${failures} service(s) not reachable (expected for stacks you did not start)." >&2
  exit 1
fi
echo "All services healthy."
