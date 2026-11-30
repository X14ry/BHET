'use strict';

const service = require('./service');

async function list(req, res) {
  res.json({ data: await service.listConnections(req.user.id) });
}

async function get(req, res) {
  res.json({ data: await service.getConnection(req.user.id, req.params.id) });
}

async function unmatch(req, res) {
  await service.unmatch(req.user.id, req.params.id);
  res.status(204).end();
}

module.exports = { list, get, unmatch };
