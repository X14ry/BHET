'use strict';

const service = require('./service');

async function list(req, res) {
  res.json({ data: await service.list(req.user.id) });
}

async function create(req, res) {
  res.status(201).json({ data: await service.create(req.user.id, req.body) });
}

async function remove(req, res) {
  await service.remove(req.user.id, req.params.id);
  res.status(204).end();
}

module.exports = { list, create, remove };
