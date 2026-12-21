## What does this PR do?

<!-- Short summary. Link the issue/task if there is one. -->
Closes #

## Type of change

- [ ] Feature (`feature/*` → `dev`)
- [ ] Bug fix
- [ ] CI/CD, Docker, Kubernetes, Terraform or Ansible change
- [ ] Tests (Playwright / Selenium / Pylenium)
- [ ] Monitoring (Prometheus / Grafana) — separate stack, not CI/CD
- [ ] Docs / screenshots only

## How was it tested?

<!-- Commands run and result, e.g. docker compose up --build, login/add/list OK -->
- [ ] App runs locally: `docker compose up --build`, login (`demo@example.com`) → add item → item in list
- [ ] Backend tests pass (`./scripts/run-tests.sh`)
- [ ] UI tests pass (tick suites run): Playwright / Selenium / Pylenium
- [ ] Kubernetes checked if manifests changed: `kubectl apply -k k8s/` + `kubectl -n devops-app get pods,svc,hpa`
- [ ] Terraform checked if infra changed: `terraform plan` reviewed (no surprise cost/credit draw)

## DevSecOps gates

- [ ] SonarQube analysis passes / quality gate green
- [ ] Trivy scan: no CRITICAL findings in `devops-frontend` / `devops-backend`
- [ ] No secrets committed (no `.env`, tokens, `*.pem`, AWS keys, Terraform state)

## Screenshots

- [ ] Evidence added to `screenshots/` as `NN-name.png` (see `docs/screenshots-checklist.md`)
- [ ] Screenshots contain no tokens, passwords or AWS account IDs
- [ ] Not applicable (explain why):

## Notes for reviewer

<!-- Anything tricky, follow-ups, or known limitations. -->
