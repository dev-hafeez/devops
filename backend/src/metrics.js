'use strict';

// Minimal Prometheus text-format metrics (no extra dependency).
// Exposes: http_requests_total, http_request_duration_seconds (histogram),
// process_uptime_seconds, nodejs_process_uptime_seconds (alias).

const startTime = Date.now();
const counters = new Map(); // key: method|route|status -> count
const buckets = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10];
// key: method|route -> { bucketCounts: [], sum, count }
const histograms = new Map();
// App-level counters so Grafana shows the APPLICATION, not just the host.
const appCounters = { app_logins_total: 0, app_items_created_total: 0, app_items_deleted_total: 0 };

function normalizeRoute(req) {
  // Prefer matched route pattern; fall back to path with numeric ids collapsed.
  if (req.route && req.route.path) {
    const base = req.baseUrl || '';
    return `${base}${req.route.path}`;
  }
  return (req.path || req.url || '/').replace(/\/\d+(?=\/|$)/g, '/:id');
}

function observe(req, res, durationSeconds) {
  const method = req.method;
  const route = normalizeRoute(req);
  const status = String(res.statusCode);
  const cKey = `${method}|${route}|${status}`;
  counters.set(cKey, (counters.get(cKey) || 0) + 1);

  const hKey = `${method}|${route}`;
  let h = histograms.get(hKey);
  if (!h) {
    h = { bucketCounts: new Array(buckets.length).fill(0), sum: 0, count: 0 };
    histograms.set(hKey, h);
  }
  h.sum += durationSeconds;
  h.count += 1;
  buckets.forEach((le, i) => {
    if (durationSeconds <= le) h.bucketCounts[i] += 1;
  });

  if (method === 'POST' && route === '/api/auth/login' && res.statusCode === 200) appCounters.app_logins_total += 1;
  if (method === 'POST' && route === '/api/items' && res.statusCode < 300) appCounters.app_items_created_total += 1;
  if (method === 'DELETE' && route.startsWith('/api/items') && res.statusCode < 300) appCounters.app_items_deleted_total += 1;
}

function metricsMiddleware(req, res, next) {
  const start = process.hrtime.bigint();
  res.on('finish', () => {
    const duration = Number(process.hrtime.bigint() - start) / 1e9;
    // Don't count the scrape itself to keep series stable, but counting is also fine.
    observe(req, res, duration);
  });
  next();
}

function escapeLabel(v) {
  return String(v).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n');
}

function renderMetrics() {
  const lines = [];
  lines.push('# HELP http_requests_total Total number of HTTP requests.');
  lines.push('# TYPE http_requests_total counter');
  for (const [key, value] of counters.entries()) {
    const [method, route, status] = key.split('|');
    lines.push(
      `http_requests_total{method="${escapeLabel(method)}",route="${escapeLabel(route)}",status="${escapeLabel(status)}"} ${value}`
    );
  }

  lines.push('# HELP http_request_duration_seconds HTTP request duration in seconds.');
  lines.push('# TYPE http_request_duration_seconds histogram');
  for (const [key, h] of histograms.entries()) {
    const [method, route] = key.split('|');
    buckets.forEach((le, i) => {
      lines.push(
        `http_request_duration_seconds_bucket{method="${escapeLabel(method)}",route="${escapeLabel(route)}",le="${le}"} ${h.bucketCounts[i]}`
      );
    });
    lines.push(
      `http_request_duration_seconds_bucket{method="${escapeLabel(method)}",route="${escapeLabel(route)}",le="+Inf"} ${h.count}`
    );
    lines.push(
      `http_request_duration_seconds_sum{method="${escapeLabel(method)}",route="${escapeLabel(route)}"} ${h.sum}`
    );
    lines.push(
      `http_request_duration_seconds_count{method="${escapeLabel(method)}",route="${escapeLabel(route)}"} ${h.count}`
    );
  }

  for (const [name, value] of Object.entries(appCounters)) {
    lines.push(`# HELP ${name} Application counter ${name}.`);
    lines.push(`# TYPE ${name} counter`);
    lines.push(`${name} ${value}`);
  }

  const uptime = (Date.now() - startTime) / 1000;
  lines.push('# HELP process_uptime_seconds Process uptime in seconds.');
  lines.push('# TYPE process_uptime_seconds gauge');
  lines.push(`process_uptime_seconds ${uptime}`);
  lines.push('# HELP nodejs_process_uptime_seconds Process uptime in seconds (alias).');
  lines.push('# TYPE nodejs_process_uptime_seconds gauge');
  lines.push(`nodejs_process_uptime_seconds ${uptime}`);
  lines.push('');
  return lines.join('\n');
}

module.exports = { metricsMiddleware, renderMetrics };
