# DevOps Semester Project — Task / Item Manager

A complete, end-to-end DevOps semester project: a small 3-tier web app
(login, add item, list items) taken all the way from source control to a
cloud deployment, with CI/CD, automated UI tests, code-quality and security
scanning, and a **separate** monitoring stack.

> **Demo login:** `demo@example.com` / `demo1234`
> (seeded demo account for local/classroom use only — change/rotate it before
> any real deployment, see [Security notes](#security-notes).)

---

## Table of contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Tech stack: 8 modules → tools → where in this repo](#tech-stack-8-modules--tools--where-in-this-repo)
- [Repository layout](#repository-layout)
- [Prerequisites](#prerequisites)
- [Quickstart — local with Docker Compose](#quickstart--local-with-docker-compose)
- [Local development without Docker](#local-development-without-docker)
- [Run on Minikube (Kubernetes)](#run-on-minikube-kubernetes)
- [Deploy to AWS EC2 with Terraform + Ansible](#deploy-to-aws-ec2-with-terraform--ansible)
- [ECS (optional)](#ecs-optional)
- [CI/CD](#cicd)
- [Testing](#testing)
- [Monitoring (separate stack)](#monitoring-separate-stack)
- [DevSecOps: SonarQube + Trivy gates](#devsecops-sonarqube--trivy-gates)
- [Git workflow](#git-workflow)
- [Mirroring to GitLab / Bitbucket](#mirroring-to-gitlab--bitbucket)
- [Screenshots](#screenshots)
- [50% vs full submission (suggested split)](#50-vs-full-submission-suggested-split)
- [Troubleshooting](#troubleshooting)
- [Security notes](#security-notes)
- [License](#license)

---

## Overview

The application itself is deliberately simple so the focus stays on the
DevOps pipeline around it:

| Tier | Technology | Port | Notes |
| --- | --- | --- | --- |
| Frontend | React + Vite, served by nginx | `8080` | Login page, add-item form, item list |
| Backend | Node.js / Express | `4000` | REST API, `GET /health`, `GET /metrics` (Prometheus) |
| Database | PostgreSQL | `5432` | Users + items; demo user seeded on first start |

Around that app, the project demonstrates:

1. **Version control** — Git/GitHub, `main` / `dev` / `feature/*` branches, pull requests.
2. **Containerisation** — Dockerfiles + Docker Compose.
3. **Orchestration** — Kubernetes on Minikube (Deployments, Services, HPA, self-healing).
4. **Infrastructure as Code** — Terraform (AWS VPC, EC2, ECR; optional ECS) + Ansible configuration.
5. **CI/CD** — Jenkins **and** GitHub Actions running the same pipeline stages.
6. **Automated testing** — Playwright, Selenium and Pylenium UI suites that can fail the pipeline.
7. **Monitoring & observability** — Prometheus + Grafana in a stack that is
   **separate from CI/CD** (its own Compose file, its own Kubernetes namespace,
   its own EC2 instance).
8. **DevSecOps** — SonarQube code-quality analysis and Trivy image scanning as pipeline gates.

Pipeline order (both Jenkins and GitHub Actions):

```text
checkout → SonarQube analysis → build images → Trivy scan (fail on CRITICAL)
         → tests (fail pipeline on failure) → push images → deploy
```

Monitoring is **not** a pipeline stage — it runs independently and scrapes
the running app. See [Monitoring](#monitoring-separate-stack).

---

## Architecture

Short version:

```text
Developer ──push/PR──▶ GitHub ──▶ Jenkins / GitHub Actions
                                      │  SonarQube · Trivy · UI tests
                                      ▼
                              Docker Hub / AWS ECR
                                      │  pull images
                                      ▼
                        AWS EC2 (app) ── Minikube ── namespace: devops-app
                                      │                  frontend · backend · PostgreSQL
                                      │  /metrics
                                      ▼
                        AWS EC2 (monitoring, separate) ── Prometheus + Grafana
```

Full diagram (Mermaid), component/port tables, data flow, and the reasoning
behind the separate monitoring stack and optional ECS:
**[docs/architecture.md](docs/architecture.md)**.

---

## Tech stack: 8 modules → tools → where in this repo

| # | Module | Tools | Where in this repo |
| --- | --- | --- | --- |
| 1 | Version control & collaboration | Git, GitHub (GitLab/Bitbucket mirror) | `.github/pull_request_template.md`, [CONTRIBUTING.md](CONTRIBUTING.md), [Git workflow](#git-workflow) |
| 2 | Containerisation | Docker, Docker Compose | `frontend/Dockerfile`, `backend/Dockerfile`, `docker-compose.yml`, `docker-compose.monitoring.yml`, `docker-compose.ci.yml` |
| 3 | Container orchestration | Kubernetes, Minikube | `k8s/` (namespace `devops-app`), `k8s/monitoring/` (namespace `monitoring`), `scripts/minikube-setup.sh` |
| 4 | Infrastructure as Code & config management | Terraform, Ansible, AWS EC2/ECR (+ optional ECS) | `terraform/`, `ansible/playbooks/site.yml`, `ansible/inventory.example.ini` |
| 5 | CI/CD | Jenkins, GitHub Actions | `Jenkinsfile`, `.github/workflows/ci-cd.yml`, `docker-compose.ci.yml` (Jenkins + SonarQube) |
| 6 | Automated testing | Playwright, Selenium, Pylenium | `tests/playwright/`, `tests/selenium/`, `tests/pylenium/`, `scripts/run-tests.sh` |
| 7 | Monitoring & observability | Prometheus, Grafana, node-exporter, cAdvisor | `monitoring/`, `docker-compose.monitoring.yml`, `k8s/monitoring/` |
| 8 | DevSecOps / code quality & security | SonarQube, Trivy | `sonar-project.properties`, Trivy stage in `Jenkinsfile` + `.github/workflows/ci-cd.yml`, `docker-compose.ci.yml` |

### Ports at a glance

| Service | Local / Docker Compose | Minikube NodePort | Notes |
| --- | --- | --- | --- |
| Frontend (nginx) | `8080` | `30080` | Main app URL |
| Backend API | `4000` | — (ClusterIP) | `/health`, `/metrics` |
| PostgreSQL | `5432` | — (ClusterIP) | Internal; don't expose publicly |
| Grafana | `3000` | `30300` | Monitoring stack |
| Prometheus | `9090` | `30900` | Monitoring stack |
| Jenkins | `8081` (host) | — | CI stack (`docker-compose.ci.yml`) |
| SonarQube | `9000` | — | CI stack (`docker-compose.ci.yml`) |

### Image names

**Docker Hub is the primary registry; ECR is the alternative.**

```text
Docker Hub : ${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}
             ${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}
AWS ECR    : ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-frontend:${IMAGE_TAG}
             ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-backend:${IMAGE_TAG}
```

---

## Repository layout

```text
.
├── README.md                      # this file
├── CONTRIBUTING.md                # branch / PR flow
├── LICENSE                        # MIT
├── .env.example                   # copy to .env (never commit .env)
├── .gitignore / .dockerignore
├── docker-compose.yml             # app stack: frontend + backend + db
├── docker-compose.monitoring.yml  # SEPARATE: prometheus + grafana + node-exporter + cadvisor
├── docker-compose.ci.yml          # jenkins + sonarqube (+ its own db)
├── Jenkinsfile                    # Jenkins pipeline
├── sonar-project.properties       # SonarQube project config
├── frontend/                      # React + Vite app, nginx, Dockerfile  (:8080)
├── backend/                       # Node/Express API, Dockerfile          (:4000, /health, /metrics)
├── k8s/                           # Kubernetes manifests, namespace devops-app
│   └── monitoring/                # Prometheus/Grafana, namespace monitoring
├── terraform/                     # VPC, app EC2, monitoring EC2, ECR, optional ECS
├── ansible/
│   ├── playbooks/site.yml         # configure EC2 hosts
│   └── inventory.example.ini      # copy to inventory.ini, fill from Terraform outputs
├── monitoring/                    # Prometheus config, Grafana provisioning/dashboards, alerts
├── tests/
│   ├── playwright/                # Playwright UI tests
│   ├── selenium/                  # Selenium UI tests
│   └── pylenium/                  # Pylenium UI tests
├── scripts/                       # build/push/deploy/test/health helper scripts
├── docs/
│   ├── architecture.md            # diagram + design decisions
│   └── screenshots-checklist.md   # what to capture for the report/viva
├── screenshots/                   # put evidence screenshots here (NN-name.png)
└── .github/
    ├── workflows/ci-cd.yml        # GitHub Actions pipeline
    └── pull_request_template.md
```

---

## Prerequisites

For the local Docker Compose quickstart you only need:

- **Docker** with the Compose plugin (`docker compose version`)
- **Git**

For the later sections, as needed:

| Tool | Needed for | Check |
| --- | --- | --- |
| Node.js 20+ and npm | Local dev without Docker, Playwright | `node --version` |
| Python 3.10+ and pip | Selenium / Pylenium tests | `python3 --version` |
| kubectl + Minikube | Kubernetes section | `kubectl version --client`, `minikube version` |
| Terraform | AWS provisioning | `terraform version` |
| Ansible | EC2 configuration | `ansible --version` |
| AWS CLI (configured) + an AWS account | EC2/ECR deploy | `aws sts get-caller-identity` |
| A Docker Hub account | Pushing images | — |
| Trivy (optional locally) | Local image scan; CI installs/runs it | `trivy --version` |

> ⚠️ **Cost / credits warning:** this project is designed for an AWS account
> **with credits on the (new, credit-based) Free Tier**. Usage draws those
> credits down, and charges can apply once credits/free allowances are used up.
> Read [instance sizing & cost](#instance-sizing--cost-read-before-apply)
> before `terraform apply`, **stop instances when not demoing**, and run
> `terraform destroy` when you are done.

---

## Quickstart — local with Docker Compose

```bash
git clone https://github.com/dev-hafeez/devops-semester-project.git
cd devops-semester-project
# If you are setting this repo up locally for the first time instead:
#   git remote add origin https://github.com/dev-hafeez/devops-semester-project.git

cp .env.example .env        # then edit .env: set real POSTGRES_PASSWORD / JWT_SECRET
docker compose up --build
```

Wait until all three services are up (`docker compose ps`), then open:

| What | URL |
| --- | --- |
| Frontend (the app) | http://localhost:8080 |
| Backend health check | http://localhost:4000/health |
| Backend metrics (Prometheus format) | http://localhost:4000/metrics |

Log in with the seeded demo account:

```text
Email:    demo@example.com
Password: demo1234
```

Try it: log in → add an item → see it in the list → refresh (it persists in
PostgreSQL). Useful commands:

```bash
docker compose ps                 # status
docker compose logs -f backend    # follow backend logs
docker compose down               # stop (data volume kept)
docker compose down -v            # stop AND delete the database volume
```

Optional stacks (each is independent — start only what you need):

```bash
docker compose -f docker-compose.monitoring.yml up -d   # Prometheus :9090, Grafana :3000
docker compose -f docker-compose.ci.yml up -d           # Jenkins :8081, SonarQube :9000
```

---

## Local development without Docker

You still need a PostgreSQL database. Easiest: run only the DB from Compose,
then run backend and frontend on your machine.

```bash
cp .env.example .env
docker compose up -d db           # PostgreSQL on localhost:5432
```

Backend (terminal 1):

```bash
cd backend
npm install
# DATABASE_URL etc. come from ../.env — export them, or set them inline:
DATABASE_URL=postgres://taskuser:<your-password>@localhost:5432/taskdb \
JWT_SECRET=dev-only-secret \
DEMO_USER_EMAIL=demo@example.com DEMO_USER_PASSWORD=demo1234 \
npm run dev        # or: npm start   → http://localhost:4000/health
```

Frontend (terminal 2):

```bash
cd frontend
npm install
npm run dev        # Vite dev server; check the printed URL (usually http://localhost:5173)
```

> In Docker/Kubernetes the frontend is built once and served by nginx on
> `:8080`; the Vite dev server above is only for local development.

---

## Run on Minikube (Kubernetes)

The app runs in namespace `devops-app`; monitoring runs in its own namespace
`monitoring`. Everything is applied with Kustomize:

```bash
kubectl apply -k k8s/
```

Easiest path — the helper script starts Minikube, enables metrics-server
(needed for the HPA), builds/loads the images, applies the manifests
(including monitoring) and prints the URLs:

```bash
./scripts/minikube-setup.sh
```

Manual equivalent:

```bash
minikube start
minikube addons enable metrics-server

# Option A: build images inside Minikube's Docker daemon
eval "$(minikube docker-env)"
./scripts/build-images.sh
# Option B: pull published images from Docker Hub/ECR instead
# (set DOCKERHUB_USERNAME / IMAGE_TAG in .env and the k8s image references)

kubectl apply -k k8s/

kubectl -n devops-app get pods,svc,hpa
kubectl -n monitoring get pods,svc
minikube ip        # then: http://<minikube-ip>:30080  (frontend)
                   #       http://<minikube-ip>:30300  (Grafana)
                   #       http://<minikube-ip>:30900  (Prometheus)
```

Things to try (great screenshot material — see
[docs/screenshots-checklist.md](docs/screenshots-checklist.md)):

```bash
# Scaling
kubectl -n devops-app scale deployment/backend --replicas=3
kubectl -n devops-app get pods -w

# Self-healing: delete a pod, Kubernetes recreates it
kubectl -n devops-app delete pod <pod-name>
kubectl -n devops-app get pods -w
```

---

## Deploy to AWS EC2 with Terraform + Ansible

Terraform provisions the infrastructure; Ansible configures the servers.
The design uses **two** EC2 instances so monitoring stays separate from the app:

| Instance | Default size | Runs |
| --- | --- | --- |
| App EC2 | `m7i-flex.large` (2 vCPU / 8 GiB, free-tier eligible on the new credit-based Free Tier) | Minikube (app namespace) + Jenkins + SonarQube |
| Monitoring EC2 | `t3.small` | Prometheus + Grafana (separate stack) |

Terraform also creates the VPC/networking. **Docker Hub is the primary
registry** (`${DOCKERHUB_USERNAME}/devops-frontend|backend`); AWS ECR
repositories (`devops-frontend`, `devops-backend`) are the alternative
registry if you prefer AWS-native image hosting. ECS is available behind a flag and is
**off by default** (`enable_ecs = false`) — see [ECS (optional)](#ecs-optional).

### Instance sizing & cost (read before apply)

This project targets an AWS account **with credits on the new, credit-based
Free Tier**, with **free-tier EC2** and **Docker Hub as the primary registry**
(ECR is the alternative — see `scripts/push-ecr.sh`).

- **App EC2 defaults to `m7i-flex.large`** (2 vCPU / 8 GiB), which is
  free-tier eligible on the new credit-based Free Tier. Minikube + Jenkins +
  SonarQube on one 8 GiB host is tight but workable **with container resource
  limits and swap enabled** (set up by the Ansible/Terraform config) — expect
  slower builds than on a larger instance, and avoid running everything
  heavy at exactly the same moment.
- The monitoring instance only runs Prometheus + Grafana, so **`t3.small`**
  is enough.
- ⚠️ **Legacy Free Tier warning:** older/legacy free-tier accounts are
  typically only eligible for `t2.micro` / `t3.micro` (1 GiB RAM). That
  **cannot run this stack** (Minikube + Jenkins + SonarQube). Check which
  Free Tier your account is on before applying; if you are on the legacy
  tier, the instance sizes above will be billed normally.
- **Credits draw down with usage.** Running instances, EBS volumes and data
  transfer consume credits / free allowances first; once those are exhausted,
  normal charges apply. It is not "free forever" — check the AWS Billing /
  Free Tier console regularly and set a budget alert.
- **STOP instances when not demoing** (`./scripts/stop-start-aws.sh stop`),
  and `terraform destroy` at the end of the project. Stopped instances do
  not consume compute credits, though EBS storage still draws a little.

### Step by step

**1. Configure AWS credentials** (never commit them):

```bash
aws configure            # or use environment variables / SSO
aws sts get-caller-identity
```

**2. Provision with Terraform:**

```bash
cd terraform
terraform init
terraform plan           # review carefully — this draws on credits / may bill
terraform apply          # type "yes" to confirm
terraform output         # note: app EC2 IP, monitoring EC2 IP (ECR URLs if using ECR)
```

Set variables (region, instance sizes, key pair name, `enable_ecs`) via
`terraform.tfvars` (git-ignored — copy the example if one is provided) or
`-var` flags. Do not hard-code secrets in `.tf` files.

**3. Build the Ansible inventory from the Terraform outputs:**

```bash
cd ../ansible
cp inventory.example.ini inventory.ini   # inventory.ini is git-ignored
# Edit inventory.ini: put the app EC2 IP in the app group and the
# monitoring EC2 IP in the monitoring group, set your SSH key path.
```

**4. Configure the servers with Ansible:**

```bash
ansible-playbook -i inventory.ini playbooks/site.yml
```

This installs Docker, kubectl/Minikube and the CI tooling on the app host,
deploys the app, and brings up Prometheus/Grafana on the monitoring host
(exact tasks: see `ansible/playbooks/site.yml`).

**5. Verify** (replace `<app-ip>` / `<monitoring-ip>` with Terraform outputs):

| What | URL |
| --- | --- |
| Frontend | `http://<app-ip>:30080` (Minikube NodePort) or `:8080` if deployed via Compose |
| Backend health | `http://<app-ip>:4000/health` (if exposed) |
| Jenkins | `http://<app-ip>:8081` |
| SonarQube | `http://<app-ip>:9000` |
| Grafana | `http://<monitoring-ip>:3000` |
| Prometheus | `http://<monitoring-ip>:9090` |

Or run the health checker:

```bash
./scripts/health-check.sh --help     # see options / environment overrides
```

Log in with the demo account, add an item, and confirm it appears in Grafana
via the backend `/metrics` scrape.

**6. Save cost — stop/start instead of leaving instances running:**

```bash
# Stop both instances when not demoing (saves credits; EBS still draws a little):
./scripts/stop-start-aws.sh stop
./scripts/stop-start-aws.sh start    # public IPs may change after start — re-check outputs/console
```

The script needs the instance IDs in the environment (see `--help`); it
never guesses. Note: after a stop/start, a non-Elastic public IP can change,
so update `ansible/inventory.ini` and any bookmarks.

**7. Tear everything down when the project is done:**

```bash
cd terraform
terraform destroy        # removes EC2, VPC, ECR repos created by this project
```

> If you used the alternative ECR registry, destroying also deletes the
> ECR repositories and their images — Docker Hub (primary) images are unaffected.

---

## ECS (optional)

Terraform can also create an ECS deployment, but it is **disabled by
default** (`enable_ecs = false`). The primary, assessed deployment path is
**EC2 + Minikube**, which demonstrates Kubernetes directly. ECS is included
as an optional extension to show the same images running on a managed AWS
container service. Only enable it deliberately (`enable_ecs = true` in your
tfvars), review `terraform plan`, and remember it adds cost. See
[docs/architecture.md](docs/architecture.md#why-ecs-is-optional) for the
reasoning.

---

## CI/CD

Both pipelines run the same stages, in the same order:

```text
checkout → SonarQube → build → Trivy (fail on CRITICAL) → tests (fail pipeline)
         → push (Docker Hub primary; ECR alternative) → deploy
```

A failing SonarQube quality gate, a CRITICAL Trivy finding, or a failing UI
test stops the pipeline before anything is pushed or deployed.

### Jenkins

Start Jenkins + SonarQube locally (or use the copy on the app EC2):

```bash
docker compose -f docker-compose.ci.yml up -d
# Jenkins:   http://localhost:8081
# SonarQube: http://localhost:9000
```

First-time setup:

1. Unlock Jenkins with the initial admin password from the container logs
   (`docker compose -f docker-compose.ci.yml logs jenkins`).
2. Install suggested plugins, plus as needed: **Pipeline**, **Git**,
   **Docker Pipeline**, **SonarQube Scanner**, **Credentials Binding**,
   **SSH Agent** (names may vary slightly by Jenkins version).
3. Configure the SonarQube server in Jenkins (Manage Jenkins → System →
   SonarQube servers) pointing at `http://sonarqube:9000` (Compose network)
   or your SonarQube URL, using the `sonar-token` credential below.
4. Create a **Pipeline** job from SCM pointing at this repo; script path
   `Jenkinsfile`. Enable the GitHub webhook / SCM polling trigger if desired.
5. Add these credentials (Manage Jenkins → Credentials) — **IDs must match
   exactly**, the `Jenkinsfile` references them by ID:

   | Credential ID | Type | Used for |
   | --- | --- | --- |
   | `dockerhub-creds` | Username + password (Docker Hub access token preferred) | Push `devops-frontend` / `devops-backend` |
   | `sonar-token` | Secret text | SonarQube analysis authentication |
   | `aws-access-key` + `aws-secret-key` | Two secret-text credentials (optional, ECR only) | ECR login/push, ECS deploy steps |
   | `ec2-ssh-key` | SSH username with private key | Deploy to the app EC2 over SSH |

6. Run **Build Now** and watch the stage view: checkout → SonarQube → build →
   Trivy → tests → push → deploy.

### GitHub Actions

Workflow: [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml).
Add these repository secrets (Settings → Secrets and variables → Actions).
**Never** put real values in the workflow file or in git:

| Secret | Used for |
| --- | --- |
| `DOCKERHUB_USERNAME` | Image names `${DOCKERHUB_USERNAME}/devops-frontend` etc. |
| `DOCKERHUB_TOKEN` | Docker Hub login (access token, not your password) |
| `SONAR_TOKEN` | SonarQube analysis |
| `SONAR_HOST_URL` | SonarQube server URL reachable from the runner |
| `AWS_ACCESS_KEY_ID` | ECR push / AWS deploy steps |
| `AWS_SECRET_ACCESS_KEY` | ECR push / AWS deploy steps |
| `AWS_REGION` | e.g. your chosen region |
| `AWS_ACCOUNT_ID` | ECR registry `${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com` |
| `EC2_HOST` | App EC2 public IP/hostname for the deploy step |
| `EC2_SSH_KEY` | Private key for SSH deploy to EC2 |
| `EC2_USER` | SSH user for deploy (e.g. `ubuntu`) |

Repository **variables** (Settings → Secrets and variables → Actions → Variables, not secrets): `AWS_REGION`, `AWS_ACCOUNT_ID` (ECR push runs only when both are set), and `DEPLOY_ENABLED=true` to enable the SSH deploy job.

> Only add the secrets for the stages you actually run (e.g. skip the AWS
> ones if you only push to Docker Hub). If a secret is missing, the related
> stage should fail loudly rather than silently skip a security gate.

---

## Testing

Three UI suites cover the same core flow (login → add item → item appears in
list) with three different tools. Any suite failing **fails the pipeline**.
Start the app first (`docker compose up --build`, or point the suites at a
deployed URL via their base-URL environment variable — see each suite's
README/config).

```bash
# Everything (backend tests + UI suites that are set up):
./scripts/run-tests.sh --help
./scripts/run-tests.sh

# Individual suites:
cd tests/playwright && npm install && npx playwright install && npx playwright test
cd tests/selenium   && pip install -r requirements.txt && pytest
cd tests/pylenium   && pip install -r requirements.txt && pytest
```

(If a suite folder uses a different runner command, its own README/config in
`tests/<suite>/` is authoritative.) Test reports/screenshots generated by
the suites are git-ignored; keep the passing report screenshot for your
submission in `screenshots/` instead.

---

## Monitoring (separate stack)

Monitoring is intentionally **separate from CI/CD**: it has its own Compose
file, its own Kubernetes namespace, and its own EC2 instance. It observes
the running app; it is never a pipeline stage and the pipeline never depends
on it. Rationale: [docs/architecture.md](docs/architecture.md#why-monitoring-is-separate-from-cicd).

Run it locally:

```bash
docker compose up -d                                    # app first
docker compose -f docker-compose.monitoring.yml up -d   # prometheus, grafana, node-exporter, cadvisor
```

| What | URL | Check |
| --- | --- | --- |
| Prometheus | http://localhost:9090 | Status → Targets: backend job **UP** (scraping `:4000/metrics`) |
| Grafana | http://localhost:3000 | Log in (default admin — change it), open the provisioned dashboard |

- **Dashboard:** Grafana is provisioned from `monitoring/` with a dashboard
  for backend request/health metrics plus host/container metrics from
  node-exporter and cAdvisor.
- **Alert:** Prometheus alert rules in `monitoring/` include a
  backend-down / target-down alert. To demo it: stop the backend
  (`docker compose stop backend`), wait for the rule's `for:` duration, and
  watch the alert go **Pending → Firing** in Prometheus (Alerts tab); start
  the backend again to resolve it.
- On Minikube the same stack runs in namespace `monitoring`
  (Grafana NodePort `30300`, Prometheus `30900`); on AWS it runs on the
  separate monitoring EC2 (`t3.small`).

---

## DevSecOps: SonarQube + Trivy gates

| Gate | Tool | Config | Pipeline behaviour |
| --- | --- | --- | --- |
| Code quality / bugs / vulnerabilities / code smells | SonarQube | `sonar-project.properties` | Analysis runs after checkout; a failed quality gate fails the pipeline |
| Container image vulnerabilities | Trivy | Stage in `Jenkinsfile` + `.github/workflows/ci-cd.yml` | Scans both images; **fails the pipeline on CRITICAL** findings |

Run them locally:

```bash
# SonarQube (start the CI stack first, create a token in SonarQube UI):
docker compose -f docker-compose.ci.yml up -d
# then run your scanner with SONAR_TOKEN set — never commit the token.

# Trivy:
trivy image ${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}
trivy image ${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}
```

If Trivy reports a CRITICAL CVE, the fix is usually updating the base image
or the vulnerable dependency and rebuilding — not lowering the gate.

---

## Git workflow

```text
main        ← stable, deployable; protected; only merged via PR
  ↑
dev         ← integration branch; features merge here first
  ↑
feature/*   ← one branch per task, e.g. feature/add-item-api
```

Flow:

1. Branch from `dev`: `git checkout dev && git pull && git checkout -b feature/<short-name>`
2. Commit in small, meaningful commits (`feat:`, `fix:`, `docs:`, `ci:` prefixes welcome).
3. Push and open a **pull request into `dev`** using the PR template
   (tests, scans, screenshots checklist).
4. CI (GitHub Actions and/or Jenkins) must pass; get a review if working in a team.
5. Merge to `dev`; when `dev` is release-ready, PR `dev` → `main` and tag the release.

Branch protection (GitHub → Settings → Branches), recommended for `main`
(and ideally `dev`): require a pull request before merging, require status
checks (CI) to pass, require branches to be up to date, block force pushes.
See [CONTRIBUTING.md](CONTRIBUTING.md) for the short version.

---

## Mirroring to GitLab / Bitbucket

Keep GitHub as the primary remote and mirror the same repo elsewhere
(useful if your institution wants a GitLab/Bitbucket copy):

```bash
# 1. Create an EMPTY repo on GitLab/Bitbucket (no README/.gitignore).
# 2. Add it as an extra remote:
git remote add gitlab <gitlab-repo-url>        # or: bitbucket
git remote -v

# 3. Push all branches and tags:
git push gitlab --all
git push gitlab --tags
```

Repeat the two `push` commands whenever you want to refresh the mirror
(or set up GitLab's built-in repository mirroring if your plan supports it).

> **CI note:** mirroring copies code, not CI configuration semantics.
> `.github/workflows/ci-cd.yml` does not run on GitLab/Bitbucket — GitLab
> needs `.gitlab-ci.yml`, Bitbucket needs `bitbucket-pipelines.yml`, and
> secrets must be re-created in that platform. The `Jenkinsfile` is portable
> as long as Jenkins can reach the mirror. For this project GitHub Actions +
> Jenkins are the assessed pipelines; the mirror is for hosting/backup.

---

## Screenshots

Evidence screenshots for the report/viva live in `screenshots/`, named
`screenshots/NN-name.png` (e.g. `screenshots/01-docker-compose-ps.png`).
The full module-by-module checklist — exact command or page to capture for
each shot — is in
**[docs/screenshots-checklist.md](docs/screenshots-checklist.md)**.

---

## 50% vs full submission (suggested split)

> ⚠️ This is a **suggested** split to confirm with your instructor — module
> numbering/weighting may differ in your course handbook.

| Submission | Suggested scope | Evidence |
| --- | --- | --- |
| **50%** | Modules 1–4 basics: Git/GitHub workflow, working app, Docker + Compose, Kubernetes on Minikube, Terraform + Ansible provisioning EC2 | Repo with branches/PRs, app login/add/list, `docker compose ps`, `kubectl get pods/svc/hpa`, scaling + self-healing, `terraform apply` outputs, Ansible recap |
| **Full (100%)** | Everything above **plus** modules 5–8: Jenkins + GitHub Actions CI/CD, Playwright/Selenium/Pylenium tests, Prometheus/Grafana monitoring (separate stack) with dashboard + alert, SonarQube + Trivy gates, and the app deployed and reachable on AWS EC2 | Pipeline stage views, test reports, SonarQube dashboard, Trivy output, Prometheus targets/alert, Grafana dashboard, live EC2 URLs |

---

## Troubleshooting

| Symptom | Likely cause / fix |
| --- | --- |
| `docker compose up` fails: port already in use | Something else is on 8080/4000/5432/3000/9090/8081/9000. Stop it or change the host port in the Compose file / `.env`. |
| Frontend loads but login fails | Backend or DB not ready yet, or wrong `DATABASE_URL`/`POSTGRES_*` in `.env`. Check `docker compose logs backend db`, then `curl localhost:4000/health`. |
| Demo login rejected | Demo user comes from `DEMO_USER_EMAIL`/`DEMO_USER_PASSWORD` env (default `demo@example.com`/`demo1234`), not DB seeding. Check backend env in `.env`, then `docker compose up -d --force-recreate backend`. |
| Backend can't connect to DB locally (no Docker) | Is `docker compose up -d db` running? Does `DATABASE_URL` password match `POSTGRES_PASSWORD`? |
| Minikube pods `ImagePullBackOff` | Image not built/loaded into Minikube and not pullable from a registry. Re-run `./scripts/minikube-setup.sh` or push to Docker Hub/ECR and check image names/tags. |
| HPA shows `<unknown>` | metrics-server not enabled: `minikube addons enable metrics-server`, wait a minute. |
| NodePort URL doesn't load | Use `minikube ip` (not `localhost` on some drivers), confirm `kubectl -n devops-app get svc`, check the pod is `Running`. |
| Terraform apply fails on credentials/quota | Run `aws sts get-caller-identity`; check region, key pair exists, and account limits/credits. Re-read `terraform plan`. |
| Ansible can't SSH to EC2 | Security group must allow SSH (22) from your IP; key path/permissions in `inventory.ini` (`chmod 400 key.pem`); IP changed after stop/start — refresh inventory. |
| Jenkins can't push to Docker Hub | Credential ID must be exactly `dockerhub-creds`; use a Docker Hub access token; check `DOCKERHUB_USERNAME`. |
| SonarQube stage fails / unauthorized | `sonar-token` (Jenkins) / `SONAR_TOKEN` (Actions) missing or expired; SonarQube URL unreachable from the runner. |
| Trivy fails the pipeline | That's the gate working: a CRITICAL CVE was found. Update base image/dependency, rebuild, re-scan. |
| Prometheus target DOWN | Backend not running or wrong scrape target in `monitoring/`; check `curl <backend>:4000/metrics` from the Prometheus network/host. |
| Grafana dashboard empty | Wrong time range, or Prometheus datasource/target down (see above). Generate traffic: log in and add items. |
| EC2 URL stopped working overnight | Instance was stopped (cost saving) or its public IP changed. Start it (`scripts/stop-start-aws.sh start`) and re-check the IP. |

---

## Security notes

- **No secrets in git.** Real values live in `.env` (git-ignored), Jenkins
  credentials, and GitHub Actions secrets. Only placeholders belong in
  `.env.example`. If a secret is ever committed, rotate it — deleting the
  commit is not enough.
- **Rotate the demo password** (`demo1234`) and set strong
  `POSTGRES_PASSWORD` / `JWT_SECRET` values for any deployment reachable
  from the internet; change Grafana/Jenkins/SonarQube default admin passwords.
- Restrict EC2 security groups: SSH (22) only from your IP; don't expose
  PostgreSQL (5432) publicly.
- Prefer Docker Hub **access tokens** and least-privilege AWS IAM users over
  passwords/root keys. Never commit `*.pem` keys or Terraform state.
- Screenshots: avoid showing tokens, passwords, or full AWS account IDs.

---

## License

MIT — see [LICENSE](LICENSE). Copyright holder placeholder: Abdul
(update the name/year in `LICENSE` before submission if needed).
