'use strict';

const service = require('./service');

async function discover(req, res) {
  const { cards, nextCursor } = await service.discover(req.user.id, req.query);
  res.set('Cache-Control', 'no-store');
  res.json({ data: cards, meta: { nextCursor } });
}

module.exports = { discover };
