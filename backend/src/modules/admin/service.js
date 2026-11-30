'use strict';

/**
 * Minimal moderation (role ADMIN, no admin UI): review reports and suspend
 * or reinstate users. Every action is audited.
 *
 * Suspending: status SUSPENDED, all refresh tokens revoked, live sockets
 * dropped, and the user's chats disappear from their partners' apps. Every
 * request re-reads the status, so the suspended account is locked out at once.
 * Connections are kept (not ended) so a reinstated user gets them back.
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const hub = require('../../sockets/hub');
const authRepo = require('../auth/repo');
const repo = require('./repo');

function toReportDto(row) {
  return {
    id: row.id,
    reason: row.reason,
    details: row.details,
    status: row.status,
    connectionId: row.connection_id,
    createdAt: row.created_at,
    reviewedBy: row.reviewed_by,
    reviewedAt: row.reviewed_at,
    // null when that account was deleted (anonymised moderation history)
    reporter: row.reporter_id ? { userId: row.reporter_id, displayName: row.reporter_name } : null,
    reported: row.reported_id
      ? {
          userId: row.reported_id,
          displayName: row.reported_name,
          email: row.reported_email,
          status: row.reported_status,
          totalReports: row.reports_against_user,
        }
      : null,
  };
}

async function listReports({ status, limit, before }) {
  const rows = await repo.listReports({ status, limit: limit + 1, beforeId: before });
  const page = rows.slice(0, limit);
  return {
    reports: page.map(toReportDto),
    nextBefore: rows.length > limit ? page.at(-1).id : null,
  };
}

async function updateReport(adminId, reportId, status) {
  await withTransaction(async (db) => {
    const report = await repo.findReport(reportId, db);
    if (!report) throw ApiError.notFound('Report not found', 'REPORT_NOT_FOUND');
    await repo.setReportStatus(reportId, status, adminId, db);
    await logAudit(
      {
        actorId: adminId,
        action: AUDIT_ACTIONS.REPORT_STATUS,
        entity: 'report',
        entityId: reportId,
      },
      db,
    );
  });
  const [row] = await repo.listReports({ id: reportId, limit: 1 });
  return toReportDto(row);
}

async function setSuspended(adminId, userId, suspend) {
  if (adminId === userId) {
    throw ApiError.unprocessable(
      'You cannot change your own account status',
      'CANNOT_MODERATE_SELF',
    );
  }
  const partners = await withTransaction(async (db) => {
    const user = await repo.findUserForUpdate(userId, db);
    if (!user || user.status === 'DELETED')
      throw ApiError.notFound('User not found', 'USER_NOT_FOUND');
    if (user.role === 'ADMIN') {
      throw ApiError.conflict(
        'Moderator accounts cannot be suspended here',
        'CANNOT_SUSPEND_ADMIN',
      );
    }
    const target = suspend ? 'SUSPENDED' : 'ACTIVE';
    if (user.status === target) return [];
    await repo.setUserStatus(userId, target, db);
    if (suspend) await authRepo.revokeAllRefreshTokens(userId, db);
    await logAudit(
      {
        actorId: adminId,
        action: suspend ? AUDIT_ACTIONS.SUSPEND : AUDIT_ACTIONS.UNSUSPEND,
        entity: 'user',
        entityId: userId,
      },
      db,
    );
    return suspend ? repo.activeConnections(userId, db) : [];
  });

  if (suspend) {
    hub.disconnectUser(userId);
    for (const { id, other_id: otherId } of partners) {
      hub.emitToUsers([otherId], 'connection:removed', { connectionId: id, reason: 'UNAVAILABLE' });
      hub.closeConnectionRoom(id);
    }
  }
  return { userId, status: suspend ? 'SUSPENDED' : 'ACTIVE' };
}

module.exports = { listReports, updateReport, setSuspended };
