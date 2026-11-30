'use strict';

const service = require('./service');

async function getPreferences(req, res) {
  res.json({ data: await service.getPreferences(req.user.id) });
}

async function updatePreferences(req, res) {
  res.json({ data: await service.updatePreferences(req.user.id, req.body) });
}

module.exports = { getPreferences, updatePreferences };
