'use strict';

/**
 * Audit trail for safety and moderation actions. Rows hold ids only, never
 * message text, report details or other personal data. When the acting user
 * deletes their account, actor_id becomes NULL (anonymised history).
 */
const { pool } = require('../config/db');

const AUDIT_ACTIONS = Object.freeze({
  UNMATCH: 'UNMATCH',
  BLOCK: 'BLOCK',
  UNBLOCK: 'UNBLOCK',
  REPORT: 'REPORT',
  DELETE_ACCOUNT: 'DELETE_ACCOUNT',
  SUSPEND: 'SUSPEND',
  UNSUSPEND: 'UNSUSPEND',
  REPORT_STATUS: 'REPORT_STATUS',
  VERIFICATION_REVIEW: 'VERIFICATION_REVIEW',
  ACTIVITY_CREATE: 'ACTIVITY_CREATE',
  ACTIVITY_UPDATE: 'ACTIVITY_UPDATE',
  ACTIVITY_DELETE: 'ACTIVITY_DELETE',
  SESSION_CANCEL: 'SESSION_CANCEL',
  SESSION_REOPEN: 'SESSION_REOPEN',
  BOOKING_CANCEL: 'BOOKING_CANCEL',
});

async function logAudit({ actorId, action, entity, entityId }, db = pool) {
  if (!Object.values(AUDIT_ACTIONS).includes(action)) {
    throw new Error(`Unknown audit action: ${action}`);
  }
  await db.query(
    'INSERT INTO audit_log (actor_id, action, entity, entity_id) VALUES (?, ?, ?, ?)',
    [actorId, action, entity, entityId],
  );
}

module.exports = { AUDIT_ACTIONS, logAudit };
