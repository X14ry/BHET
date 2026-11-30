'use strict';

const service = require('./service');

async function list(req, res) {
  res.set('Cache-Control', 'private, max-age=600');
  res.json({ data: await service.listVenues(req.query) });
}

module.exports = { list };
