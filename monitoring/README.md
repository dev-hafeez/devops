# Monitoring — Prometheus & Grafana

## Monitoring is separate from CI/CD (by design)

Neither the Jenkins pipeline nor GitHub Actions deploys, restarts, or
reconfigures monitoring. Pipelines only build/scan/test/push/deploy the
**app** (`docker-compose.yml`). Monitoring runs independently via
`docker-compose.monitoring.yml`, because:

- **Observability must survive deploys** — if a deploy breaks the app, the
  dashboards/alerts watching it must still be up to show what happened.
- **A broken pipeline can't blind you** — CI failures never take Grafana down.
- **Different lifecycle & sizing** — on AWS the app/CI host is a free-tier
  `m7i-flex.large` (8 GiB) while monitoring gets its own `t3.small`; they
  scale, patch, and restart independently.

## What's here

| File | Purpose |
|---|---|
| `prometheus.yml` | Scrape jobs: `backend` (`host.docker.internal:4000/metrics`), `prometheus` (`localhost:9090`), `node-exporter` (`node-exporter:9100`), `cadvisor` (`cadvisor:8080`); loads `alerts.yml` |
| `alerts.yml` | `AppDown`, `BackendHighErrorRate`, `HighCpuUsage`, `HighMemoryUsage` |
| `grafana/provisioning/datasources/datasource.yml` | Prometheus datasource (`http://prometheus:9090`, uid `prometheus`, default) — auto-provisioned, no clicking |
| `grafana/provisioning/dashboards/dashboards.yml` | Dashboard provider watching `/var/lib/grafana/dashboards` |
| `grafana/dashboards/devops-overview.json` | "DevOps Overview" dashboard (9 panels, auto-loaded into the *DevOps* folder) |

## Ports

| Service | URL |
|---|---|
| Grafana | http://localhost:3000 |
| Prometheus | http://localhost:9090 |
| Frontend (app) | http://localhost:8080 |
| Backend health / metrics | http://localhost:4000/health · http://localhost:4000/metrics |
| Jenkins / SonarQube | http://localhost:8081 · http://localhost:9000 |

## Run it

```bash
docker compose -f docker-compose.yml up -d              # app first
docker compose -f docker-compose.monitoring.yml up -d   # monitoring (separate!)
```

On Linux, the monitoring compose file needs
`extra_hosts: ["host.docker.internal:host-gateway"]` on the Prometheus
service so it can scrape the backend published on the host at `:4000`.
If monitoring runs on a different host than the app (the AWS layout),
change the `backend` target in `prometheus.yml` to the app host's private
IP/DNS, e.g. `10.0.0.10:4000`.

## Verify targets are UP

1. Open http://localhost:9090/targets — `backend`, `prometheus`,
   `node-exporter`, and `cadvisor` should all show **UP**.
2. Query `up` at http://localhost:9090/graph — expect `1` for every job.
3. `curl http://localhost:4000/metrics` should show
   `http_requests_total{method,route,status}`.
4. Open Grafana http://localhost:3000 → *DevOps* folder → **DevOps Overview**
   (datasource and dashboard are provisioned automatically).

If `backend` is DOWN: is the app stack up? Does `:4000/health` respond?
Is `host.docker.internal` resolvable inside the Prometheus container?

## Dashboard panels

App Up (stat) · Backend request rate by status · Backend p95 response
duration (`http_request_duration_seconds` histogram — if the backend names
this metric differently, adjust that one panel query) · Backend 5xx error
ratio · Host CPU % · Host memory % (node-exporter) · Container CPU/memory
(cAdvisor) · Scrape targets up.

## Alerts explained

| Alert | Fires when | Severity |
|---|---|---|
| `AppDown` | `up{job="backend"} == 0` for 1m — Prometheus can't scrape `/metrics` | critical |
| `BackendHighErrorRate` | 5xx share of `http_requests_total` > 5% over 5m (with traffic) for 2m | warning |
| `HighCpuUsage` | Host CPU > 80% for 5m (node-exporter idle-rate based) | warning |
| `HighMemoryUsage` | Host memory > 85% for 5m (`MemAvailable` based) | warning |

Firing/pending alerts: http://localhost:9090/alerts. Alertmanager is
intentionally optional (commented in `prometheus.yml`) — add it only if you
want email/Slack notifications. Quick alert demo for screenshots: stop the
backend (`docker compose stop backend`), wait ~1 minute, screenshot the
firing `AppDown` alert and the Grafana *App Up = DOWN* panel, then start it again.
