# DevSecOps — SonarQube & Trivy Gates

Security checks are built into both pipelines (Jenkins + GitHub Actions) at
the same points, so a finding blocks the release no matter which CI runs:

```
checkout → SonarQube scan → build images → Trivy scan → tests → push → deploy
              (code quality/     (image CVEs,              (Docker Hub primary,
               vulnerabilities)   fail on CRITICAL)         ECR optional)
```

Monitoring (Prometheus/Grafana) is deliberately **not** part of this flow —
see `monitoring/README.md`.

## SonarQube (static analysis — code)

- **What:** bugs, vulnerabilities, code smells, duplication, coverage in
  `frontend/src` + `backend/src` (config: `sonar-project.properties`,
  project key `devops-semester-project`).
- **Where:** Jenkins *SonarQube Analysis* stage (`withSonarQubeEnv` +
  `sonarsource/sonar-scanner-cli` image) and the GitHub Actions `sonar` job
  (scanner CLI; skipped with a warning if `SONAR_TOKEN`/`SONAR_HOST_URL`
  secrets are absent, e.g. on forks).
- **Server:** http://localhost:9000 (`docker-compose.ci.yml`); on the 8 GiB
  free-tier app/CI host (`m7i-flex.large`) cap SonarQube at ~2–3 GiB and
  Jenkins heap at ~2 GiB, and add swap.
- **Fail criteria:** the scan itself must succeed; enable the quality gate
  (`waitForQualityGate` in the Jenkinsfile, currently commented with setup
  notes) to fail the pipeline when the gate (new-code bugs/vulns/coverage)
  is red. Fix or explicitly accept issues in the SonarQube UI — don't lower
  the gate to make a build pass.

## Trivy (container image scanning — dependencies & OS packages)

- **What:** known CVEs in the built `devops-frontend` and `devops-backend`
  images (base image + npm dependencies).
- **Where:** Jenkins *Trivy Scan* stage (`aquasec/trivy` image) and the
  `aquasecurity/trivy-action` steps in GitHub Actions — both run **before**
  tests/push, on the exact images that would be published.
- **Fail criteria (hard gate):** `--severity CRITICAL --exit-code 1` — any
  CRITICAL vulnerability fails the pipeline; nothing is pushed or deployed.
  HIGH/MEDIUM findings are reported but don't block (fix them anyway when a
  base-image bump is cheap).
- **Exceptions:** `.trivyignore` — one CVE per line with justification,
  owner, and review date. No blanket/wildcard ignores.

## How to read the reports

- **Trivy:** Jenkins archives `reports/trivy-*.txt`; GitHub Actions uploads
  `trivy-frontend.txt` / `trivy-backend.txt` as build artifacts. Each row:
  library, CVE id, severity, installed vs fixed version. Triage order:
  CRITICAL with a fixed version → bump base image/dependency, rebuild, rescan.
  No fix available → assess reachability, then either accept via
  `.trivyignore` (documented) or change the base image.
- **SonarQube:** http://localhost:9000 → project *DevOps Semester Project* →
  Overview (quality gate, ratings), Issues (filter by severity/type),
  Measures (coverage, duplication). New-code view shows what *your* change
  introduced vs pre-existing debt.
- **Local pre-checks:**
  ```bash
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
    aquasec/trivy:latest image --severity CRITICAL --exit-code 1 \
    $DOCKERHUB_USERNAME/devops-backend:latest
  ```

## Screenshot tips (for the report/viva)

1. SonarQube project Overview with the quality gate + ratings visible.
2. A Jenkins stage view / GitHub Actions run graph showing the full order:
   SonarQube → Build → Trivy → Tests → Push (→ Deploy gated).
3. One Trivy report (table output) — ideally before/after fixing a CRITICAL
   by bumping a base image, showing the gate go red → green.
4. The failing-gate moment: a run blocked at *Trivy Scan* proves the gate
   actually gates (keep one such run in history; don't delete it).
5. Grafana *DevOps Overview* + Prometheus `/targets` all UP (monitoring is
   separate from CI/CD — say so explicitly in the caption).
