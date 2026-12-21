'use strict';

const express = require('express');
const cors = require('cors');
const { metricsMiddleware, renderMetrics } = require('./metrics');
const { signToken, requireAuth, getDemoUser, timingSafeStringEqual } = require('./auth');
const db = require('./db');

function createApp() {
  const app = express();
  app.disable('x-powered-by');

  // Helmet-like security headers, set manually (no extra dependency).
  app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('X-XSS-Protection', '0');
    res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
    if (process.env.NODE_ENV === 'production') {
      res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
    }
    next();
  });

  app.use(cors());
  app.use(express.json({ limit: '100kb' }));
  app.use(metricsMiddleware);

  app.get('/health', (req, res) => {
    res.json({ status: 'ok', db: db.dbStatus(), uptime: process.uptime() });
  });

  app.get('/metrics', (req, res) => {
    res.setHeader('Content-Type', 'text/plain; version=0.0.4; charset=utf-8');
    res.send(renderMetrics());
  });

  app.post('/api/auth/login', (req, res) => {
    const { email, password } = req.body || {};
    if (typeof email !== 'string' || typeof password !== 'string' || !email || !password) {
      return res.status(400).json({ error: 'email and password are required' });
    }
    const demo = getDemoUser();
    const emailOk = timingSafeStringEqual(email.trim().toLowerCase(), demo.email.toLowerCase());
    const passwordOk = timingSafeStringEqual(password, demo.password);
    if (!emailOk || !passwordOk) {
      return res.status(401).json({ error: 'Invalid credentials' });
    }
    const token = signToken({ sub: demo.email, email: demo.email });
    return res.json({ token, user: { email: demo.email } });
  });

  app.get('/api/items', requireAuth, async (req, res) => {
    try {
      const items = await db.listItems();
      res.json({ items });
    } catch (err) {
      console.error('[api] list items failed:', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  });

  app.post('/api/items', requireAuth, async (req, res) => {
    const { title, description } = req.body || {};
    if (typeof title !== 'string' || !title.trim()) {
      return res.status(400).json({ error: 'title is required' });
    }
    if (title.trim().length > 200) {
      return res.status(400).json({ error: 'title must be at most 200 characters' });
    }
    if (description !== undefined && typeof description !== 'string') {
      return res.status(400).json({ error: 'description must be a string' });
    }
    if (description && description.length > 1000) {
      return res.status(400).json({ error: 'description must be at most 1000 characters' });
    }
    try {
      const item = await db.createItem(title.trim(), (description || '').trim());
      res.status(201).json({ item });
    } catch (err) {
      console.error('[api] create item failed:', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  });

  app.delete('/api/items/:id', requireAuth, async (req, res) => {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({ error: 'invalid id' });
    }
    try {
      const deleted = await db.deleteItem(id);
      if (!deleted) return res.status(404).json({ error: 'Item not found' });
      return res.status(204).send();
    } catch (err) {
      console.error('[api] delete item failed:', err.message);
      return res.status(500).json({ error: 'Internal server error' });
    }
  });

  app.use('/api', (req, res) => res.status(404).json({ error: 'Not found' }));

  // JSON parse errors etc.
  app.use((err, req, res, next) => {
    if (err && err.type === 'entity.parse.failed') {
      return res.status(400).json({ error: 'Invalid JSON' });
    }
    console.error('[api] unhandled error:', err && err.message);
    return res.status(500).json({ error: 'Internal server error' });
  });

  return app;
}

module.exports = { createApp };
