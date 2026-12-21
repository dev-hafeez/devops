# UI Tests — Playwright, Selenium & Pylenium

Three equivalent UI suites cover the same flows against the task manager
frontend, so the project demonstrates all three frameworks on one contract:

1. Wrong password → error shown, still on login
2. Login as demo user → item list visible
3. Add an item → it appears in the list
4. View the item list (≥ 1 row)
5. Logout → back on the login form

**Shared contract**

| Thing | Value |
|---|---|
| Frontend | `http://localhost:8080` (`BASE_URL` env overrides) |
| Backend health | `http://localhost:4000/health` |
| Demo login | `demo@example.com` / `demo1234` (`DEMO_EMAIL`/`DEMO_PASSWORD` override) |
| Selectors | `data-testid` only: `login-email`, `login-password`, `login-submit`, `item-title`, `item-description`, `add-item-submit`, `item-list`, `item-row`, `logout` |

## Prerequisite: start the app

```bash
docker compose up -d --build          # frontend :8080, backend :4000, db
curl http://localhost:4000/health     # wait until this succeeds
```

(Monitoring is separate — `docker-compose.monitoring.yml` is not needed for tests.)

## Run locally

### Playwright (`tests/playwright/`) — the suite CI runs

```bash
cd tests/playwright
npm install
npx playwright install chromium        # one-time browser download
npm test                               # BASE_URL=http://localhost:8080 by default
npm run report                         # open the HTML report after a run
```

### Selenium (`tests/selenium/`)

Needs Chrome/Chromium installed; Selenium Manager fetches the matching
ChromeDriver automatically (no webdriver-manager).

```bash
cd tests/selenium
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
pytest -v                              # BASE_URL env overrides the target
```

### Pylenium (`tests/pylenium/`)

Config (base URL, headless Chrome, wait time) is in `pylenium.json`.

```bash
cd tests/pylenium
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
pytest -v                              # or: pytest --base_url=http://localhost:8080
```

## How CI runs them

- **GitHub Actions** (`.github/workflows/ci-cd.yml`, job `build-scan-test`):
  builds both images → Trivy scan (fails on CRITICAL) → backend `npm test` →
  `docker compose up -d` → waits for `:4000/health` and `:8080` → installs
  Playwright + Chromium → `npx playwright test` with `BASE_URL=http://localhost:8080`.
  HTML report, traces/screenshots and Trivy reports are uploaded as artifacts
  even on failure; a failing test fails the job, so nothing is pushed/deployed.
- **Jenkins** (`Jenkinsfile`, stages *Backend Tests* + *UI Tests*): same order;
  Playwright runs in the official `mcr.microsoft.com/playwright` image against
  the compose stack, reports are archived in the `post` block.
- Selenium and Pylenium are run locally / on demand (same flows, same
  selectors) to keep CI fast and non-flaky; either can be dropped into the
  pipeline as an extra stage/job with the commands above — they only need the
  app stack up and `BASE_URL` set.

## Notes

- Tests use unique item titles (timestamped) so re-runs don't collide.
- Suites run serially against the shared demo account — don't parallelise
  against one backend instance.
- If a selector fails, check the frontend still renders the `data-testid`
  attributes listed above before debugging the test.
