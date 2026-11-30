'use strict';

const service = require('./service');

async function registerDeviceToken(req, res) {
  await service.registerDeviceToken(req.user.id, req.body);
  res.status(204).end();
}

async function removeDeviceToken(req, res) {
  await service.removeDeviceToken(req.user.id, req.body);
  res.status(204).end();
}

module.exports = { registerDeviceToken, removeDeviceToken };
