'use strict';

const service = require('./service');

async function propose(req, res) {
  res.status(201).json({ data: await service.propose(req.user.id, req.params.id, req.body) });
}

async function listForConnection(req, res) {
  res.json({ data: await service.listForConnection(req.user.id, req.params.id) });
}

async function listMine(req, res) {
  res.json({ data: await service.listMine(req.user.id, req.query) });
}

async function get(req, res) {
  res.json({ data: await service.getPlan(req.user.id, req.params.id) });
}

async function act(req, res) {
  res.json({ data: await service.act(req.user.id, req.params.id, req.body.action) });
}

async function shareText(req, res) {
  const text = await service.shareText(req.user.id, req.params.id);
  res.set('Cache-Control', 'no-store');
  res.type('text/plain; charset=utf-8').send(text);
}

module.exports = { propose, listForConnection, listMine, get, act, shareText };
