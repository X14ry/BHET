'use strict';

const service = require('./service');
const verification = require('../verification/service');

async function summary(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await service.summary() });
}

async function listUsers(req, res) {
  const { users, nextBefore } = await service.listUsers(req.query);
  res.set('Cache-Control', 'no-store');
  res.json({ data: users, meta: { nextBefore } });
}

async function listVerifications(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await service.listVerifications(req.query) });
}

async function listReports(req, res) {
  const { reports, nextBefore } = await service.listReports(req.query);
  res.set('Cache-Control', 'no-store');
  res.json({ data: reports, meta: { nextBefore } });
}

async function updateReport(req, res) {
  res.json({ data: await service.updateReport(req.user.id, req.params.id, req.body.status) });
}

async function suspend(req, res) {
  res.json({ data: await service.setSuspended(req.user.id, req.params.id, true) });
}

async function unsuspend(req, res) {
  res.json({ data: await service.setSuspended(req.user.id, req.params.id, false) });
}

async function reviewVerification(req, res) {
  res.json({
    data: await verification.review(req.user.id, req.params.id, req.body.status),
  });
}

module.exports = {
  summary,
  listUsers,
  listVerifications,
  listReports,
  updateReport,
  suspend,
  unsuspend,
  reviewVerification,
};
