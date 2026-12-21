'use strict';

// PostgreSQL-backed items store with in-memory fallback.
// If DATABASE_URL is unset, or the DB is unreachable at startup (e.g. in
// tests / local dev without Docker), we fall back to an in-memory store so
// the API still runs. Health reports db: "ok" | "memory" | "error".

let pool = null;
let mode = 'memory'; // 'postgres' | 'memory'
let memoryItems = [];
let nextId = 1;

async function initDb() {
  const url = process.env.DATABASE_URL;
  if (!url) {
    console.warn('[db] DATABASE_URL not set; using in-memory store');
    mode = 'memory';
    return mode;
  }
  try {
    // Required lazily so tests without a DB don't need pg to connect.
    const { Pool } = require('pg');
    pool = new Pool({ connectionString: url, connectionTimeoutMillis: 3000 });
    await pool.query(`
      CREATE TABLE IF NOT EXISTS items (
        id SERIAL PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT DEFAULT '',
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    `);
    mode = 'postgres';
    console.log('[db] connected to PostgreSQL, items table ready');
  } catch (err) {
    console.warn(`[db] PostgreSQL unreachable (${err.message}); falling back to in-memory store`);
    if (pool) {
      try { await pool.end(); } catch { /* ignore */ }
      pool = null;
    }
    mode = 'memory';
  }
  return mode;
}

function dbStatus() {
  return mode === 'postgres' ? 'ok' : 'memory';
}

async function listItems() {
  if (mode === 'postgres' && pool) {
    const { rows } = await pool.query(
      'SELECT id, title, description, created_at FROM items ORDER BY id ASC'
    );
    return rows;
  }
  return [...memoryItems];
}

async function createItem(title, description) {
  if (mode === 'postgres' && pool) {
    const { rows } = await pool.query(
      'INSERT INTO items (title, description) VALUES ($1, $2) RETURNING id, title, description, created_at',
      [title, description || '']
    );
    return rows[0];
  }
  const item = {
    id: nextId++,
    title,
    description: description || '',
    created_at: new Date().toISOString(),
  };
  memoryItems.push(item);
  return item;
}

async function deleteItem(id) {
  if (mode === 'postgres' && pool) {
    const result = await pool.query('DELETE FROM items WHERE id = $1', [id]);
    return result.rowCount > 0;
  }
  const before = memoryItems.length;
  memoryItems = memoryItems.filter((i) => i.id !== id);
  return memoryItems.length < before;
}

// Test helper: reset in-memory state.
function _resetMemory() {
  memoryItems = [];
  nextId = 1;
}

async function closeDb() {
  if (pool) {
    try { await pool.end(); } catch { /* ignore */ }
    pool = null;
  }
}

module.exports = { initDb, dbStatus, listItems, createItem, deleteItem, closeDb, _resetMemory };
