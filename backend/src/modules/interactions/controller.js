'use strict';

const service = require('./service');

async function create(req, res) {
  res.json({ data: await service.interact(req.user.id, req.body) });
}

module.exports = { create };
