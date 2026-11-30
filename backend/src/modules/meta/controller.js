'use strict';

const service = require('./service');

/** Catalogs change only when seeds change, so clients may cache them for an hour. */
function cacheable(res) {
  res.set('Cache-Control', 'public, max-age=3600');
}

async function interests(req, res) {
  cacheable(res);
  res.json({ data: await service.interests() });
}

async function areas(req, res) {
  cacheable(res);
  res.json({ data: await service.areas() });
}

async function reportReasons(req, res) {
  cacheable(res);
  res.json({ data: await service.reportReasons() });
}

async function genders(req, res) {
  cacheable(res);
  res.json({ data: service.genders() });
}

async function randomIcebreakers(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await service.randomIcebreakers(req.query.count) });
}

module.exports = { interests, areas, reportReasons, genders, randomIcebreakers };
