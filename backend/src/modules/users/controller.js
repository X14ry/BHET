'use strict';

const account = require('./account');

async function exportData(req, res) {
  const data = await account.exportData(req.user.id);
  res.set('Cache-Control', 'no-store');
  res.set('Content-Disposition', `attachment; filename="bhet-export-${req.user.id}.json"`);
  res.json({ data });
}

async function deleteAccount(req, res) {
  await account.deleteAccount(req.user.id, req.body);
  res.status(204).end();
}

module.exports = { exportData, deleteAccount };
