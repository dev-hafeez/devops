# Contributing

Repo: `dev-hafeez/devops-semester-project`
(`https://github.com/dev-hafeez/devops-semester-project.git`)

## Branch model

```text
main        ← stable, deployable; protected; merge only via pull request
  ↑
dev         ← integration branch; all features land here first
  ↑
feature/*   ← one branch per task, branched from dev
              e.g. feature/add-item-api, feature/grafana-dashboard
```

Use `fix/*` for bug fixes and `docs/*` for documentation-only work if you
prefer; the flow is the same.

## Workflow

1. **Sync and branch**
   ```bash
   git checkout dev
   git pull origin dev
   git checkout -b feature/<short-name>
   ```
   First-time local setup of this repo:
   `git remote add origin https://github.com/dev-hafeez/devops-semester-project.git`
2. **Work in small commits** with clear messages. Conventional prefixes are
   welcome: `feat:`, `fix:`, `docs:`, `ci:`, `test:`, `chore:`.
3. **Test before pushing**
   ```bash
   cp .env.example .env        # first time only; never commit .env
   docker compose up --build   # login demo@example.com / demo1234, add + list items
   ./scripts/run-tests.sh --all   # backend + Playwright/Selenium/Pylenium
   ```
4. **Push and open a pull request into `dev`** (not directly into `main`).
   Fill in the PR template checklist: tests, SonarQube/Trivy gates,
   screenshots (`screenshots/NN-name.png`, see
   `docs/screenshots-checklist.md`).
5. **CI must pass** — GitHub Actions (`.github/workflows/ci-cd.yml`) and/or
   Jenkins (`Jenkinsfile`): checkout → SonarQube → build → Trivy (fail on
   CRITICAL) → tests (fail pipeline) → push → deploy. Fix red checks on the
   feature branch; don't merge around them.
6. **Review, then merge** into `dev`. Delete the feature branch after merge.
7. **Release:** when `dev` is ready, open a PR `dev` → `main`, merge after
   checks pass, and tag the release (e.g. `v1.0.0`).

## Branch protection (recommended)

For `main` (and ideally `dev`) in GitHub → Settings → Branches: require a
pull request before merging, require status checks (CI) to pass, require
branches to be up to date before merging, and block force pushes.

## Rules

- **Never commit secrets** — no `.env`, tokens, passwords, `*.pem` keys,
  AWS credentials, or Terraform state. Use `.env.example` placeholders,
  Jenkins credentials, and GitHub Actions secrets.
- Docker Hub is the **primary** registry
  (`${DOCKERHUB_USERNAME}/devops-frontend|backend`); ECR is the alternative.
- Monitoring (`monitoring/`, `docker-compose.monitoring.yml`,
  `k8s/monitoring/`) stays **separate from CI/CD** — don't add it as a
  pipeline stage.
- AWS runs on credits/free-tier: **stop EC2 instances when not demoing**
  (`./scripts/stop-start-aws.sh stop`); don't leave them running.
- Keep README/docs updated in the same PR as the change they describe.
