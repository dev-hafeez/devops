'use strict';

const { createApp } = require('./app');
const db = require('./db');

const PORT = Number(process.env.PORT || 4000);

async function main() {
  await db.initDb();
  const app = createApp();
  const server = app.listen(PORT, () => {
    console.log(`[backend] listening on port ${PORT} (NODE_ENV=${process.env.NODE_ENV || 'development'}, db=${db.dbStatus()})`);
  });

  const shutdown = (signal) => {
    console.log(`[backend] ${signal} received, shutting down`);
    server.close(async () => {
      await db.closeDb();
      process.exit(0);
    });
    setTimeout(() => process.exit(1), 10000).unref();
  };
  process.on('SIGTERM', () => shutdown('SIGTERM'));
  process.on('SIGINT', () => shutdown('SIGINT'));
}

if (require.main === module) {
  main().catch((err) => {
    console.error('[backend] failed to start:', err);
    process.exit(1);
  });
}

module.exports = { main };
