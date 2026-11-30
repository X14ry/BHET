'use strict';

const { pingDb } = require('../../config/db');

/** GET /health: 200 when the API and database are up, 503 when the database is down. */
async function getHealth(req, res) {
  const dbUp = await pingDb();
  res.status(dbUp ? 200 : 503).json({
    data: { status: dbUp ? 'ok' : 'degraded', db: dbUp ? 'up' : 'down' },
  });
}

module.exports = { getHealth };
