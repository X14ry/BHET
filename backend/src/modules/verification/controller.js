'use strict';

const service = require('./service');

async function get(req, res) {
  res.json({ data: await service.get(req.user.id) });
}

async function completeStep(req, res) {
  res.json({ data: await service.completeStep(req.user.id, req.params.step) });
}

async function submit(req, res) {
  res.json({ data: await service.submit(req.user.id) });
}

module.exports = { get, completeStep, submit };
