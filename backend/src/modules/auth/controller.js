'use strict';

/** HTTP adapters for the auth service. No business rules or SQL here. */
const service = require('./service');

const clientInfo = (req) => ({ userAgent: req.get('user-agent') });

async function register(req, res) {
  res.status(201).json({ data: await service.register(req.body) });
}

async function verifyEmail(req, res) {
  res.json({ data: await service.verifyEmail(req.body) });
}

async function resendOtp(req, res) {
  res.json({ data: await service.resendOtp(req.body) });
}

async function login(req, res) {
  res.json({ data: await service.login(req.body, clientInfo(req)) });
}

async function refresh(req, res) {
  res.json({ data: await service.refresh(req.body, clientInfo(req)) });
}

async function logout(req, res) {
  await service.logout(req.body);
  res.status(204).end();
}

async function forgotPassword(req, res) {
  res.json({ data: await service.forgotPassword(req.body) });
}

async function resetPassword(req, res) {
  res.json({ data: await service.resetPassword(req.body) });
}

async function changePassword(req, res) {
  res.json({ data: await service.changePassword(req.user.id, req.body, clientInfo(req)) });
}

module.exports = {
  register,
  verifyEmail,
  resendOtp,
  login,
  refresh,
  logout,
  forgotPassword,
  resetPassword,
  changePassword,
};
