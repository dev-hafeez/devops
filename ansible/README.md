# Ansible — server configuration

Configures the two EC2 hosts provisioned by Terraform (`../terraform/`).
Terraform only installs python3; Ansible does everything else.

| Host | Playbook | Roles | Result |
|------|----------|-------|--------|
| App/CI (`[app]`) | `playbooks/app-server.yml` | common, docker, minikube, app, ci | Minikube app (NodePort 30080) + Jenkins (8081) + SonarQube (9000) |
| Monitoring (`[monitoring]`) | `playbooks/monitoring-server.yml` | common, docker, monitoring | Prometheus (9090) + Grafana (3000), separate from CI/CD |

## Prerequisites

- Ansible on your machine (`pipx install ansible` or your OS package).
  Only built-in modules are used, so no extra collections are needed.
- Terraform applied; note the `app_public_ip` / `monitoring_public_ip`
  outputs. Also note the app server's **private** IP (EC2 console) for
  `app_server_private_ip` below.
- SSH access as `ubuntu` with the key pair from Terraform.

## Setup

```bash
cd ansible
cp inventory.example.ini inventory.ini   # fill in the Terraform IPs
# Edit group_vars/all.yml: dockerhub_username, repo_url if needed.
# Set the app server's private IP so Prometheus scrapes over the VPC:
#   in inventory.ini under [monitoring:vars] or group_vars/all.yml:
#   app_server_private_ip: 10.0.1.x
```

## Secrets (Ansible Vault)

`group_vars/all.yml` contains only `CHANGE_ME` placeholders. Put real
values in a vault-encrypted file — never commit plaintext secrets:

```bash
ansible-vault create group_vars/vault.yml
# inside vault.yml:
#   postgres_password: "..."
#   jwt_secret: "..."
#   grafana_admin_password: "..."
ansible-playbook playbooks/site.yml --ask-vault-pass
```

(Vault variables override the placeholders in `all.yml`. The app role
creates the Kubernetes `app-secret` imperatively from these values and
templates `.env` with mode `0600` and `no_log: true`.)

## Run

```bash
ansible -m ping all                      # connectivity check
ansible-playbook playbooks/site.yml --check --diff   # dry run first
ansible-playbook playbooks/site.yml                  # app + monitoring
ansible-playbook playbooks/app-server.yml            # just the app/CI host
ansible-playbook playbooks/monitoring-server.yml     # just monitoring
```

`--check` reports what would change without applying it (note: `command`
tasks such as `minikube start` / `docker compose up` are skipped or report
conservatively in check mode).

## What each role does

- **common** — apt packages, UTC timezone, deploy user, `/opt/devops-app`,
  and a **4 GB swap file** (`fallocate`/`mkswap`/`swapon` + `/etc/fstab`,
  idempotent) so the 8 GiB free-tier host survives Minikube + Jenkins +
  SonarQube. UFW is installed but not enabled (AWS security groups are the
  firewall; set `common_enable_ufw: true` only after reviewing rules).
- **docker** — Docker CE + Compose plugin from Docker's official apt repo,
  service enabled, `ubuntu` added to the `docker` group.
- **minikube** — pinned kubectl/Minikube, `minikube start --driver=docker
  --memory=4096 --cpus=2` (leaves room for Jenkins/SonarQube on 8 GiB),
  metrics-server + ingress addons enabled.
- **app** — clones the repo, templates `.env`, then deploys by
  `deploy_mode` (`group_vars/all.yml`): `minikube` (default,
  `kubectl apply -k k8s/`, frontend on NodePort 30080) or `compose`
  (`docker compose up -d`, frontend on host port 8080).
- **ci** — `docker compose -f docker-compose.ci.yml up -d`
  (Jenkins 8081, SonarQube 9000).
- **monitoring** — clones the repo, templates `monitoring/prometheus.yml`
  so Prometheus scrapes the **app server's** address
  (`<app_server_private_ip>:4000/metrics`) instead of the repo default
  `host.docker.internal:4000`, then
  `docker compose -f docker-compose.monitoring.yml up -d`.

## Monitoring scrape note

In `minikube` deploy mode the backend Service is ClusterIP-only, so
`app-server:4000` is not reachable from the monitoring host. Options:
use the in-cluster monitoring namespace (`../k8s/monitoring/`, which
scrapes `backend.devops-app.svc.cluster.local:4000`), run the app in
`compose` mode, or port-forward on the app host:
`kubectl -n devops-app port-forward --address 0.0.0.0 svc/backend 4000:4000`.
Terraform's app security group allows port 4000 only from the monitoring
security group.

## After stop/start (saving credits)

Public IPs change when instances stop/start. Update `inventory.ini`
(and `app_server_private_ip` if it changed), then re-run the playbooks —
they are idempotent.
