#!/usr/bin/env bash
# Run backend tests and (optionally) the UI test suites.
# Usage: ./scripts/run-tests.sh [--backend] [--playwright] [--selenium]
#                                [--pylenium] [--ui] [--all]
# No flags = backend tests only. Any failing suite exits non-zero
# (in CI this fails the pipeline, as intended).
# Env: BASE_URL (default http://localhost:8080) for UI suites.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/run-tests.sh [flags]

  (no flags)     Backend tests only
  --backend      Backend tests (npm test in backend/, if defined)
  --playwright   Playwright UI suite  (tests/playwright)
  --selenium     Selenium UI suite    (tests/selenium)
  --pylenium     Pylenium UI suite    (tests/pylenium)
  --ui           All three UI suites
  --all          Backend + all UI suites

Environment:
  BASE_URL       App URL for UI suites (default: http://localhost:8080)
                 Start the app first: docker compose up --build
EOF
}

RUN_BACKEND=0 RUN_PLAYWRIGHT=0 RUN_SELENIUM=0 RUN_PYLENIUM=0
if [ "$#" -eq 0 ]; then RUN_BACKEND=1; fi
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    --backend) RUN_BACKEND=1 ;;
    --playwright) RUN_PLAYWRIGHT=1 ;;
    --selenium) RUN_SELENIUM=1 ;;
    --pylenium) RUN_PYLENIUM=1 ;;
    --ui) RUN_PLAYWRIGHT=1; RUN_SELENIUM=1; RUN_PYLENIUM=1 ;;
    --all) RUN_BACKEND=1; RUN_PLAYWRIGHT=1; RUN_SELENIUM=1; RUN_PYLENIUM=1 ;;
    *) echo "ERROR: unknown flag: $arg" >&2; usage >&2; exit 1 ;;
  esac
done

cd "$(dirname "$0")/.."
export BASE_URL="${BASE_URL:-http://localhost:8080}"
failures=0

run() {  # run <name> <command...>
  local name="$1"; shift
  echo "=== ${name} ==="
  if "$@"; then echo "PASS: ${name}"; else echo "FAIL: ${name}" >&2; failures=$((failures+1)); fi
  echo
}

if [ "$RUN_BACKEND" -eq 1 ]; then
  if [ -f backend/package.json ] && grep -q '"test"' backend/package.json; then
    run "backend tests" bash -c 'cd backend && npm test'
  else
    echo "=== backend tests === (no test script in backend/package.json — skipping)"
  fi
fi

[ "$RUN_PLAYWRIGHT" -eq 1 ] && \
  run "Playwright UI tests" bash -c 'cd tests/playwright && npx playwright test'
[ "$RUN_SELENIUM" -eq 1 ] && \
  run "Selenium UI tests" bash -c 'cd tests/selenium && python3 -m pytest'
[ "$RUN_PYLENIUM" -eq 1 ] && \
  run "Pylenium UI tests" bash -c 'cd tests/pylenium && python3 -m pytest'

if [ "$failures" -ne 0 ]; then
  echo "${failures} test suite(s) FAILED" >&2
  exit 1
fi
echo "All requested test suites passed."
