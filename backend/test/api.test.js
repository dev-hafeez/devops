'use strict';

// Tests run without PostgreSQL: DATABASE_URL must be unset so the
// in-memory fallback is used.
delete process.env.DATABASE_URL;
process.env.JWT_SECRET = process.env.JWT_SECRET || 'test-secret';
process.env.DEMO_USER_EMAIL = 'demo@example.com';
process.env.DEMO_USER_PASSWORD = 'demo1234';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const db = require('../src/db');

let server;
let base;

before(async () => {
  await db.initDb(); // no DATABASE_URL -> memory mode
  db._resetMemory();
  server = createApp().listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
  await db.closeDb();
});

async function login() {
  const res = await fetch(`${base}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'demo@example.com', password: 'demo1234' }),
  });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.ok(body.token, 'token present');
  assert.equal(body.user.email, 'demo@example.com');
  return body.token;
}

test('GET /health returns ok with db status', async () => {
  const res = await fetch(`${base}/health`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.status, 'ok');
  assert.ok('db' in body, 'health includes db status field');
});

test('GET /metrics returns Prometheus text', async () => {
  // Generate a request first so counters exist.
  await fetch(`${base}/health`);
  const res = await fetch(`${base}/metrics`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type') || '', /text\/plain/);
  const text = await res.text();
  assert.match(text, /http_requests_total/);
  assert.match(text, /http_request_duration_seconds/);
  assert.match(text, /process_uptime_seconds/);
});

test('login succeeds with demo credentials', async () => {
  await login();
});

test('login fails with wrong password', async () => {
  const res = await fetch(`${base}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'demo@example.com', password: 'wrong' }),
  });
  assert.equal(res.status, 401);
});

test('login validates missing fields', async () => {
  const res = await fetch(`${base}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'demo@example.com' }),
  });
  assert.equal(res.status, 400);
});

test('GET /api/items without token is unauthorized', async () => {
  const res = await fetch(`${base}/api/items`);
  assert.equal(res.status, 401);
});

test('POST /api/items without token is unauthorized', async () => {
  const res = await fetch(`${base}/api/items`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ title: 'nope' }),
  });
  assert.equal(res.status, 401);
});

test('add and list items with token', async () => {
  const token = await login();
  const createRes = await fetch(`${base}/api/items`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ title: 'Write DevOps report', description: 'Part A' }),
  });
  assert.equal(createRes.status, 201);
  const created = await createRes.json();
  assert.equal(created.item.title, 'Write DevOps report');
  assert.ok(created.item.id);

  const listRes = await fetch(`${base}/api/items`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(listRes.status, 200);
  const listed = await listRes.json();
  assert.ok(Array.isArray(listed.items));
  assert.ok(listed.items.some((i) => i.title === 'Write DevOps report'));
});

test('add item validates empty title', async () => {
  const token = await login();
  const res = await fetch(`${base}/api/items`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ title: '   ' }),
  });
  assert.equal(res.status, 400);
});

test('delete item with token', async () => {
  const token = await login();
  const createRes = await fetch(`${base}/api/items`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ title: 'To be deleted' }),
  });
  const { item } = await createRes.json();
  const delRes = await fetch(`${base}/api/items/${item.id}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(delRes.status, 204);
  const listRes = await fetch(`${base}/api/items`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const listed = await listRes.json();
  assert.ok(!listed.items.some((i) => i.id === item.id));
});
