'use strict';

const service = require('./service');

async function list(req, res) {
  const { messages, nextBefore } = await service.listMessages(
    req.user.id,
    req.params.id,
    req.query,
  );
  res.set('Cache-Control', 'no-store');
  res.json({ data: messages, meta: { nextBefore } });
}

/** 201 for a new message, 200 when a retried clientId returns the stored one. */
async function send(req, res) {
  const { message, created } = await service.sendMessage(req.user.id, req.params.id, req.body);
  res.status(created ? 201 : 200).json({ data: message });
}

async function read(req, res) {
  res.json({ data: await service.markRead(req.user.id, req.params.id, req.body) });
}

module.exports = { list, send, read };
