'use strict';

/** HTTP + Socket.IO bootstrap with graceful shutdown. */
const http = require('http');
const { env } = require('./config/env');
const logger = require('./config/logger');
const app = require('./app');
const { pingDb, closePool } = require('./config/db');
const { createSocketServer } = require('./sockets');
const hub = require('./sockets/hub');
const { startCheckinScheduler } = require('./modules/meetups/checkin');

const SHUTDOWN_TIMEOUT_MS = 10_000;

const server = http.createServer(app);
const io = createSocketServer(server);

server.on('error', (err) => {
  if (err.code === 'EADDRINUSE') {
    logger.fatal(`Port ${env.PORT} is already in use. Stop the other process or change PORT.`);
  } else {
    logger.fatal({ err }, 'HTTP server error');
  }
  process.exit(1);
});

let shuttingDown = false;
let stopCheckins = () => {};

/** Stops accepting work, disconnects sockets, closes HTTP, then the DB pool. */
function shutdown(reason) {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info(`${reason}: shutting down gracefully`);

  const forceExit = setTimeout(() => {
    logger.error('Graceful shutdown timed out; forcing exit');
    process.exit(1);
  }, SHUTDOWN_TIMEOUT_MS);
  forceExit.unref();

  stopCheckins();
  hub.detach();
  server.closeIdleConnections();
  // io.close() disconnects every socket and closes the underlying HTTP server.
  io.close(async (closeErr) => {
    try {
      await closePool();
    } catch (err) {
      logger.error({ err }, 'Error while closing the database pool');
    }
    process.exit(closeErr ? 1 : 0);
  });
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('unhandledRejection', (err) => {
  logger.error({ err }, 'Unhandled promise rejection');
  shutdown('unhandledRejection');
});

async function start() {
  const dbUp = await pingDb();
  if (!dbUp) {
    logger.warn(
      'Database is not reachable at startup; /health will report db "down". Check DB_* in backend/.env',
    );
  }
  server.listen(env.PORT, env.HOST, () => {
    logger.info(
      `BHET API + Socket.IO listening on http://${env.HOST}:${env.PORT} (${env.NODE_ENV})`,
    );
    logger.info(`Push notifications: ${env.FCM_ENABLED ? 'on (FCM)' : 'off (FCM_ENABLED=false)'}`);
    stopCheckins = startCheckinScheduler();
  });
}

start();
