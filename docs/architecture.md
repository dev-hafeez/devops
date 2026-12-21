# Architecture

DevOps semester project: a 3-tier task/item manager (login, add item, list
items) with CI/CD, automated tests, DevSecOps scanning, and monitoring that
is **separate from CI/CD**. Demo login: `demo@example.com` / `demo1234`
(local/classroom only — rotate before any real deployment).

- GitHub repo: `dev-hafeez/devops-semester-project`
  (`https://github.com/dev-hafeez/devops-semester-project.git`)
- Primary registry: **Docker Hub** — `${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}`,
  `${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}`
  (`DOCKERHUB_USERNAME` is a placeholder until set in `.env` / CI secrets).
- Alternative registry: AWS ECR —
  `${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-frontend|backend:${IMAGE_TAG}`.
- AWS target: account with credits on the new credit-based Free Tier;
  app EC2 `m7i-flex.large` (2 vCPU / 8 GiB, free-tier eligible on that tier),
  monitoring EC2 `t3.small`. Legacy free-tier `t2/t3.micro` cannot run this stack.

## Diagram

```mermaid
flowchart LR
    DEV["Developer"] -->|"push / pull request<br/>main · dev · feature/*"| GH["GitHub<br/>dev-hafeez/devops-semester-project"]

    subgraph CICD["CI/CD (Jenkins and/or GitHub Actions)"]
        direction TB
        CO["checkout"] --> SONAR["SonarQube analysis<br/>:9000"]
        SONAR --> BUILD["build images<br/>frontend + backend"]
        BUILD --> TRIVY["Trivy scan<br/>fail on CRITICAL"]
        TRIVY --> TESTS["UI tests<br/>Playwright · Selenium · Pylenium<br/>fail pipeline on failure"]
        TESTS --> PUSH["push images"]
        PUSH --> DEPLOY["deploy"]
    end

    GH --> CO
    PUSH --> DH["Docker Hub (primary)<br/>devops-frontend · devops-backend"]
    PUSH -.->|"alternative"| ECR["AWS ECR (alternative)<br/>devops-frontend · devops-backend"]

    subgraph AWS["AWS (Terraform-provisioned, Ansible-configured)"]
        subgraph APP["App EC2 — m7i-flex.large (2 vCPU / 8 GiB)"]
            direction TB
            JENK["Jenkins :8081"] 
            SQ["SonarQube :9000"]
            subgraph MK["Minikube — namespace devops-app"]
                FE["frontend<br/>React/Vite + nginx :8080<br/>NodePort 30080"]
                BE["backend<br/>Node/Express :4000<br/>/health · /metrics"]
                DB[("PostgreSQL :5432")]
                FE --> BE --> DB
            end
        end
        subgraph MON["Monitoring EC2 — t3.small (SEPARATE)"]
            PROM["Prometheus :9090"]
            GRAF["Grafana :3000"]
            NE["node-exporter"]
            CA["cAdvisor"]
            PROM --> GRAF
        end
    end

    DH -->|"pull"| MK
    ECR -.->|"pull (alternative)"| MK
    DEPLOY -->|"SSH / kubectl rollout"| MK
    PROM -->|"scrape GET /metrics"| BE
    PROM --> NE
    PROM --> CA

    TF["Terraform<br/>terraform/"] -->|"VPC · EC2 · (ECR) · ECS off by default"| AWS
    ANS["Ansible<br/>ansible/playbooks/site.yml"] -->|"configure hosts"| APP
    ANS -->|"configure hosts"| MON
    USER["User / examiner"] -->|"http://app:30080"| FE
    USER -->|"dashboard"| GRAF
```

Locally the same pieces run with Docker Compose instead of Minikube/EC2:
`docker-compose.yml` (app), `docker-compose.monitoring.yml` (monitoring,
separate), `docker-compose.ci.yml` (Jenkins + SonarQube). On Minikube,
monitoring runs in namespace `monitoring` (Grafana NodePort `30300`,
Prometheus `30900`); the app is in namespace `devops-app`
(`kubectl apply -k k8s/`).

## Components

| Component | Technology | Where | Role |
| --- | --- | --- | --- |
| Frontend | React + Vite, nginx | `frontend/`, `:8080` | Login, add item, list items |
| Backend | Node.js / Express | `backend/`, `:4000` | REST API, JWT auth, `/health`, `/metrics` |
| Database | PostgreSQL | `:5432` | Users + items, demo user seeded |
| Source control | Git, GitHub | `dev-hafeez/devops-semester-project` | `main`/`dev`/`feature/*`, PRs |
| CI/CD | Jenkins, GitHub Actions | `Jenkinsfile`, `.github/workflows/ci-cd.yml` | Same stage order in both |
| Code quality | SonarQube | `:9000`, `sonar-project.properties` | Quality gate after checkout |
| Image security | Trivy | CI stage | Fail pipeline on CRITICAL |
| UI tests | Playwright, Selenium, Pylenium | `tests/playwright\|selenium\|pylenium` | Login → add → list; failure fails pipeline |
| Registry (primary) | Docker Hub | `${DOCKERHUB_USERNAME}/devops-*` | Image distribution |
| Registry (alternative) | AWS ECR | `${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-*` | AWS-native alternative |
| Orchestration | Kubernetes / Minikube | `k8s/` ns `devops-app`, `k8s/monitoring/` ns `monitoring` | Deployments, Services, HPA, self-healing |
| Provisioning | Terraform | `terraform/` | VPC, app EC2, monitoring EC2, ECR, optional ECS (`enable_ecs=false`) |
| Configuration | Ansible | `ansible/playbooks/site.yml`, `ansible/inventory.example.ini` | Install/configure Docker, Minikube, CI + monitoring hosts |
| Monitoring | Prometheus, Grafana, node-exporter, cAdvisor | `monitoring/`, `docker-compose.monitoring.yml` | Metrics, dashboard, alerts — separate stack |

## Ports

| Service | Compose / host | Minikube NodePort | Exposure |
| --- | --- | --- | --- |
| Frontend | `8080` | `30080` | Public (app URL) |
| Backend | `4000` | — (ClusterIP) | Via frontend / health checks |
| PostgreSQL | `5432` | — (ClusterIP) | Internal only — never public |
| Grafana | `3000` | `30300` | Monitoring EC2 / local |
| Prometheus | `9090` | `30900` | Monitoring EC2 / local |
| Jenkins | `8081` (host) | — | App EC2 / local CI stack |
| SonarQube | `9000` | — | App EC2 / local CI stack |

## Data flow

1. **User flow:** browser → frontend (nginx serves the React app, proxies API
   calls) → backend (verifies JWT, validates input) → PostgreSQL. Login
   returns a token; add-item and list requests carry it.
2. **Delivery flow:** developer pushes / opens a PR → GitHub → Jenkins or
   GitHub Actions runs checkout → SonarQube → build → Trivy (fail CRITICAL)
   → tests (fail pipeline) → push to Docker Hub (primary) or ECR
   (alternative) → deploy to the app EC2 / Minikube (`kubectl` rollout or
   Compose pull + up, see `scripts/deploy-ec2.sh`).
3. **Provisioning flow:** Terraform creates VPC + EC2 instances (+ ECR if
   used); its outputs (IPs) fill `ansible/inventory.ini` (from
   `ansible/inventory.example.ini`); Ansible configures both hosts.
4. **Observability flow:** Prometheus (separate monitoring EC2 / stack)
   scrapes backend `GET /metrics`, node-exporter and cAdvisor; Grafana
   visualises them; Prometheus alert rules fire (e.g. backend target down).
   Nothing in CI/CD depends on this flow.

## Why monitoring is separate from CI/CD

- **Different lifecycles:** CI/CD is episodic (runs on push/PR); monitoring
  must run continuously, including while pipelines are idle or broken.
- **Failure isolation:** if Jenkins/GitHub Actions or a deploy fails,
  monitoring still shows the state of the running app — exactly when you
  need it most. Conversely, restarting Grafana never blocks a release.
- **Resource isolation:** on the credit/free-tier budget the app EC2 is an
  `m7i-flex.large` (8 GiB) already sharing Minikube + Jenkins + SonarQube
  (with resource limits + swap). Prometheus/Grafana get their own
  `t3.small` so metric retention and dashboards don't compete with builds.
- **Clear boundaries in code:** separate Compose file
  (`docker-compose.monitoring.yml`), separate Kubernetes namespace
  (`monitoring` vs `devops-app`), separate EC2 instance, config under
  `monitoring/`. The pipeline has no monitoring stage.

## Why ECS is optional

The assessed deployment target is **AWS EC2** running Minikube, which
demonstrates Kubernetes directly (pods, services, HPA, self-healing) — the
orchestration module. ECS is a managed AWS container service that would run
the same images without Kubernetes; including it behind
`enable_ecs = false` (default off in `terraform/`) shows awareness of the
managed alternative without doubling the running cost/credit draw or
splitting focus. Enable it only deliberately, after reviewing
`terraform plan`.

## Instance sizing, credits and cost

- App EC2: **`m7i-flex.large`** (2 vCPU / 8 GiB) — free-tier eligible on the
  **new credit-based Free Tier**; runs Minikube + Jenkins + SonarQube with
  container resource limits and swap to fit 8 GiB.
- Monitoring EC2: **`t3.small`** — Prometheus + Grafana only.
- ⚠️ Legacy Free Tier accounts typically only get `t2.micro`/`t3.micro`
  (1 GiB), which **cannot** run this stack; those sizes would be billed.
- Credits draw down with usage (compute, EBS, transfer); once credits/free
  allowances are exhausted, normal charges apply. **Stop instances when not
  demoing** (`scripts/stop-start-aws.sh stop`) and `terraform destroy` at
  the end. Set a budget alert.

## Scaling and self-healing

- **Replicas:** frontend/backend run as Kubernetes Deployments; replica
  counts can be raised manually
  (`kubectl -n devops-app scale deployment/backend --replicas=3`) and the
  Service load-balances across ready pods.
- **Autoscaling:** a HorizontalPodAutoscaler (HPA) scales replicas on CPU
  utilisation (requires metrics-server:
  `minikube addons enable metrics-server`). On a single-node Minikube this
  demonstrates the mechanism; true node scaling would need a multi-node
  cluster (e.g. EKS) — out of scope for the credit budget.
- **Self-healing:** if a pod crashes or is deleted
  (`kubectl -n devops-app delete pod <name>`), the Deployment controller
  recreates it to match the desired replica count; readiness/liveness
  probes (backend `/health`) keep unready pods out of the Service and
  restart hung ones.
- **Limits:** PostgreSQL is a single instance (stateful, not horizontally
  scaled here); the single EC2/Minikube node is a single point of failure.
  Both are acceptable semester-project trade-offs and worth stating in the
  viva rather than hiding.
