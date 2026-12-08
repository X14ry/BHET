'use strict';

const service = require('./service');
const verification = require('../verification/service');
const activities = require('./activities');
const sessions = require('./sessions');
const devTools = require('./devTools');

async function summary(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await service.summary() });
}

async function revenue(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await service.revenue(req.query) });
}

async function listPayments(req, res) {
  const { payments, nextBefore } = await service.listPayments(req.query);
  res.set('Cache-Control', 'no-store');
  res.json({ data: payments, meta: { nextBefore } });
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

async function listActivities(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await activities.list(req.query) });
}

async function getActivity(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await activities.get(req.params.id) });
}

async function createActivity(req, res) {
  res.status(201).json({ data: await activities.create(req.user.id, req.body) });
}

async function updateActivity(req, res) {
  res.json({ data: await activities.update(req.user.id, req.params.id, req.body) });
}

async function deleteActivity(req, res) {
  await activities.remove(req.user.id, req.params.id);
  res.status(204).end();
}

async function listSessions(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await sessions.listSessions(req.params.id) });
}

async function sessionBookings(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await sessions.sessionBookings(req.params.id, req.query.startsAt) });
}

async function cancelSession(req, res) {
  res.json({ data: await sessions.cancelSession(req.user.id, req.params.id, req.body) });
}

async function reopenSession(req, res) {
  res.json({ data: await sessions.reopenSession(req.user.id, req.params.id, req.body) });
}

async function cancelBooking(req, res) {
  res.json({ data: await sessions.cancelBooking(req.user.id, req.params.id, req.body) });
}

async function devStatus(req, res) {
  res.set('Cache-Control', 'no-store');
  res.json({ data: await devTools.status() });
}

async function devDemoBookings(req, res) {
  res.status(201).json({ data: await devTools.demoBookings(req.params.id, req.body) });
}

async function devWalletCredit(req, res) {
  res.json({ data: await devTools.walletCredit(req.body) });
}

async function devRemoveDemoAttendees(req, res) {
  res.json({ data: await devTools.removeDemoAttendees() });
}

module.exports = {
  listSessions,
  sessionBookings,
  cancelSession,
  reopenSession,
  cancelBooking,
  devStatus,
  devDemoBookings,
  devWalletCredit,
  devRemoveDemoAttendees,
  summary,
  listActivities,
  getActivity,
  createActivity,
  updateActivity,
  deleteActivity,
  revenue,
  listPayments,
  listUsers,
  listVerifications,
  listReports,
  updateReport,
  suspend,
  unsuspend,
  reviewVerification,
};
