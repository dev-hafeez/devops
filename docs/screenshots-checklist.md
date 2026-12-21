# Screenshots checklist

Evidence to capture for the report / viva, grouped by module. Save every
shot under `screenshots/` using the naming convention below, and tick items
off as you go.

## Naming convention

```text
screenshots/NN-name.png
```

- `NN` = two-digit sequence number, roughly in module order
  (`01-…`, `02-…`, …) so the folder sorts into report order.
- `name` = short kebab-case description, e.g.
  `screenshots/07-kubectl-get-pods.png`,
  `screenshots/21-grafana-dashboard.png`.
- PNG preferred. Keep the originals; crop copies for the report if needed.
- `screenshots/.gitkeep` keeps the (otherwise empty) folder in git.
  Screenshots themselves are **not** git-ignored — committing the evidence
  is usually desirable (check size / your instructor's preference).

## Tips before you capture

- **Hide secrets:** never show tokens, passwords, private keys, `.env`
  contents, or full AWS account IDs / access keys. Blur or crop them out.
  Public IPs of demo EC2 instances are usually fine, but avoid leaving
  long-lived IPs + open ports advertised after the demo — stop the
  instances when not demoing.
- Show the **command and its output** together in terminal shots, with a
  readable font size; maximise the window first.
- For browser shots, include the URL bar (proves where it ran: localhost,
  Minikube IP:NodePort, or EC2 IP) and use a clean browser profile.
- Capture **before/after pairs** where the checklist says so (scaling,
  self-healing, alert firing/resolving) — the pair is the evidence.
- Note the date/context in the report caption, not burned into the image.

---

## Module 1 — Git / GitHub

- [ ] `01-github-repo.png` — GitHub repo home:
  `https://github.com/dev-hafeez/devops-semester-project` (README rendered,
  file tree visible).
- [ ] `02-github-branches.png` — Branches page showing `main`, `dev` and at
  least one `feature/*` branch.
- [ ] `03-github-pull-request.png` — A pull request into `dev` (or `dev` →
  `main`) showing the PR template checklist filled in and CI checks passing.
- [ ] `04-github-branch-protection.png` — Settings → Branches: protection
  rule for `main` (PR required, status checks required), if configured.
- [ ] `05-git-log.png` — Terminal: `git log --oneline --graph --all` showing
  branching/merging history.

## Module 2 — Docker / Docker Compose (app)

- [ ] `06-docker-compose-up.png` — Terminal: `docker compose up --build`
  completing (or `docker compose ps` right after).
- [ ] `07-docker-ps.png` — `docker ps` showing frontend (`8080`), backend
  (`4000`) and db (`5432`) containers up/healthy.
- [ ] `08-docker-images.png` — `docker images` showing
  `${DOCKERHUB_USERNAME}/devops-frontend` and `devops-backend` with tags.
- [ ] `09-app-login.png` — Browser `http://localhost:8080` login page;
  log in as `demo@example.com` (don't show the password being typed).
- [ ] `10-app-add-list.png` — App after adding an item: item visible in the
  list (add a recognisable item name, e.g. "Demo item for viva").
- [ ] `11-backend-health-metrics.png` — Browser/terminal:
  `curl http://localhost:4000/health` and a snippet of
  `curl http://localhost:4000/metrics`.

## Module 3 — Kubernetes / Minikube

- [ ] `12-minikube-status.png` — `minikube status` and `kubectl cluster-info`
  (or the output of `./scripts/minikube-setup.sh`).
- [ ] `13-kubectl-get-all.png` — `kubectl -n devops-app get pods,svc,hpa`
  (all pods `Running`, frontend NodePort `30080`, HPA present).
- [ ] `14-kubectl-monitoring-ns.png` — `kubectl -n monitoring get pods,svc`
  (Grafana `30300`, Prometheus `30900`) — proves separate namespace.
- [ ] `15-app-on-minikube.png` — Browser: `http://<minikube-ip>:30080`
  logged in, item list visible.
- [ ] `16-scaling-before.png` — `kubectl -n devops-app get pods` before scaling.
- [ ] `17-scaling-after.png` — After
  `kubectl -n devops-app scale deployment/backend --replicas=3`:
  `kubectl -n devops-app get pods` showing the extra replicas `Running`.
- [ ] `18-self-healing.png` — `kubectl -n devops-app delete pod <pod>` then
  `kubectl -n devops-app get pods -w` showing the replacement pod being
  created (`ContainerCreating` → `Running`); include pod ages/names so the
  new pod is visibly different.

## Module 4 — Terraform + Ansible / AWS EC2

- [ ] `19-terraform-plan.png` — `terraform plan` summary (resources to add:
  VPC, app EC2 `m7i-flex.large`, monitoring EC2 `t3.small`).
  ⚠️ Crop/blur AWS account ID if shown.
- [ ] `20-terraform-apply-outputs.png` — `terraform apply` completion +
  `terraform output` (app/monitoring IPs). Blur account ID.
- [ ] `21-aws-console-ec2.png` — AWS Console → EC2 → Instances: both
  instances `Running` with instance types visible. Blur account ID.
- [ ] `22-ansible-playbook.png` — `ansible-playbook -i inventory.ini playbooks/site.yml`
  running (tasks executing, no failures).
- [ ] `23-ansible-recap.png` — The final `PLAY RECAP` (ok/changed counts,
  `failed=0`) for both hosts.
- [ ] `24-app-on-ec2.png` — Browser: app on the app EC2
  (`http://<app-ip>:30080`), logged in with an item added — the headline
  "deployed on AWS" shot.
- [ ] `25-ec2-stopped-cost-saving.png` (optional) — Instances stopped after
  the demo / `scripts/stop-start-aws.sh stop` output, evidencing credit
  saving. ⚠️ Only if you actually stopped them.

## Module 5 — CI/CD (Jenkins + GitHub Actions)

- [ ] `26-jenkins-stages.png` — Jenkins pipeline stage view, all stages
  green: checkout → SonarQube → build → Trivy → tests → push → deploy
  (`http://localhost:8081` or `http://<app-ip>:8081`).
- [ ] `27-jenkins-console.png` — Jenkins console output tail showing
  `Finished: SUCCESS` (and image push to Docker Hub).
- [ ] `28-github-actions-run.png` — GitHub → Actions: a successful
  `ci-cd.yml` run with all jobs/steps green.
- [ ] `29-dockerhub-images.png` — Docker Hub repository page for
  `devops-frontend` / `devops-backend` showing pushed tags.
  (ECR console shot instead/additionally only if you used the ECR
  alternative registry.)

## Module 6 — Automated testing

- [ ] `30-playwright-report.png` — Playwright test run/report all passing
  (`cd tests/playwright && npx playwright test`, or the HTML report).
- [ ] `31-selenium-report.png` — Selenium suite passing
  (`cd tests/selenium && pytest` summary line).
- [ ] `32-pylenium-report.png` — Pylenium suite passing
  (`cd tests/pylenium && pytest` summary line).
- [ ] `33-tests-in-pipeline.png` (optional) — The test stage inside the
  Jenkins/GitHub Actions run, proving tests gate the pipeline.

## Module 7 — Monitoring (Prometheus + Grafana, separate stack)

- [ ] `34-monitoring-compose-ps.png` —
  `docker compose -f docker-compose.monitoring.yml ps` (prometheus `9090`,
  grafana `3000`, node-exporter, cadvisor) — or the monitoring EC2
  equivalent. Shows monitoring is its own stack.
- [ ] `35-prometheus-targets.png` — Prometheus `http://localhost:9090`
  (or `http://<monitoring-ip>:9090`) → Status → Targets: backend job **UP**.
- [ ] `36-prometheus-alert-firing.png` — Prometheus → Alerts: backend-down
  alert **Firing** after stopping the backend
  (`docker compose stop backend`, wait for the rule duration).
- [ ] `37-prometheus-alert-resolved.png` — Same page after
  `docker compose start backend`: alert resolved/inactive.
- [ ] `38-grafana-dashboard.png` — Grafana `http://localhost:3000`
  (or `http://<monitoring-ip>:3000`) provisioned dashboard with data
  (generate traffic first: log in, add a few items). Full-window shot.

## Module 8 — DevSecOps (SonarQube + Trivy)

- [ ] `39-sonarqube-dashboard.png` — SonarQube `http://localhost:9000`
  (or `http://<app-ip>:9000`) project dashboard: quality gate status,
  bugs/vulnerabilities/code smells, coverage if shown.
- [ ] `40-trivy-output.png` — Terminal/CI log: Trivy scan of
  `devops-frontend` and `devops-backend` with the severity summary
  (no CRITICAL, or CRITICAL found → fixed → re-scanned clean; capture the
  clean final run, keep the failing one too if telling that story).

## Final / submission

- [ ] `41-readme-github.png` (optional) — README rendered on GitHub with
  architecture/docs links working.
- [ ] Confirm every file matches `screenshots/NN-name.png`, no secrets are
  visible in any shot, and captions in the report reference the filenames.
