'use strict';

const service = require('./service');

async function block(req, res) {
  res.json({ data: await service.block(req.user.id, req.body.userId) });
}

async function unblock(req, res) {
  await service.unblock(req.user.id, req.params.userId);
  res.status(204).end();
}

async function listBlocks(req, res) {
  res.json({ data: await service.listBlocks(req.user.id) });
}

async function report(req, res) {
  res.status(201).json({ data: await service.report(req.user.id, req.body) });
}

module.exports = { block, unblock, listBlocks, report };
