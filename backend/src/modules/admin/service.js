'use strict';

/**
 * Moderation (role ADMIN): review reports, suspend or reinstate users and
 * review verifications. The web admin panel (React, admin-web/, built into
 * backend/public/admin and served at /admin) uses these routes. Every action is audited; the lists only read.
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

async function summary() {
  const row = await repo.summary();
  return {
    reports: { open: Number(row.open_reports), reviewing: Number(row.reviewing_reports) },
    pendingVerifications: Number(row.pending_verifications),
    users: { active: Number(row.active_users), suspended: Number(row.suspended_users) },
    revenue: { receivedNpr: Number(row.esewa_in) },
  };
}

/**
 * Money for the admin panel, over an optional { from, to } range.
 *
 * eSewa is the only way money comes in (`received`). Paying for an activity
 * from the wallet spends money that came in earlier as a top-up, so
 * `events.grossNpr` counts eSewa and wallet payments for bookings, and a
 * refund (always into the wallet) takes it back off. All time:
 * received = events.netNpr + walletHeldNpr.
 */
async function revenue(range) {
  const [totals, activities] = await Promise.all([
    repo.revenueTotals(range),
    repo.revenueByActivity(range),
  ]);
  const n = Number;
  return {
    range: { from: range.from ?? null, to: range.to ?? null },
    received: {
      totalNpr: n(totals.esewa_in),
      count: n(totals.esewa_count),
      bookingsNpr: n(totals.esewa_bookings),
      topUpsNpr: n(totals.esewa_top_ups),
      simulatedNpr: n(totals.simulated),
    },
    events: {
      paidBookings: n(totals.event_count),
      grossNpr: n(totals.event_gross),
      fromWalletNpr: n(totals.event_wallet),
      refundedNpr: n(totals.refunded),
      netNpr: n(totals.event_gross) - n(totals.refunded),
    },
    walletHeldNpr: n(totals.wallet_held),
    byActivity: activities.map((row) => ({
      activityId: row.id,
      title: row.title,
      category: row.category,
      priceNpr: row.price_npr,
      isActive: Boolean(row.is_active),
      paidBookings: n(row.paid_bookings),
      payers: n(row.payers),
      grossNpr: n(row.gross),
      refundedNpr: n(row.refunded),
      netNpr: n(row.gross) - n(row.refunded),
    })),
  };
}

/** Payments newest first: who paid, how much, how, and for which activity. */
async function listPayments(filters) {
  const { limit, before, ...rest } = filters;
  const rows = await repo.listPayments({ ...rest, limit: limit + 1, beforeId: before });
  const page = rows.slice(0, limit);
  return {
    payments: page.map((row) => ({
      id: row.id,
      purpose: row.purpose,
      method: row.method,
      amountNpr: row.amount_npr,
      status: row.status,
      simulated: row.provider_ref === 'SIMULATED',
      providerRef: row.provider_ref,
      transactionUuid: row.transaction_uuid,
      createdAt: row.created_at,
      completedAt: row.completed_at,
      user: {
        userId: row.user_id,
        displayName: row.display_name,
        email: row.email,
        status: row.user_status,
      },
      booking: row.booking_id
        ? {
            id: row.booking_id,
            reference: row.reference,
            status: row.booking_status,
            startsAt: row.starts_at,
            attendeeName: row.attendee_name,
            refundedNpr: Number(row.refunded),
          }
        : null,
      activity: row.activity_id ? { id: row.activity_id, title: row.activity_title } : null,
    })),
    nextBefore: rows.length > limit ? page.at(-1).id : null,
  };
}

async function listUsers({ q, status, limit, before }) {
  const rows = await repo.listUsers({ q, status, limit: limit + 1, beforeId: before });
  const page = rows.slice(0, limit);
  return {
    users: page.map((row) => ({
      userId: row.id,
      email: row.email,
      displayName: row.display_name,
      role: row.role,
      status: row.status,
      emailVerified: Boolean(row.email_verified),
      verification: row.verification_status,
      totalReports: Number(row.reports_against_user),
      createdAt: row.created_at,
      lastActiveAt: row.last_active_at,
    })),
    nextBefore: rows.length > limit ? page.at(-1).id : null,
  };
}

async function listVerifications({ status, limit }) {
  const rows = await repo.listVerifications({ status, limit });
  return rows.map((row) => ({
    userId: row.user_id,
    displayName: row.display_name,
    email: row.email,
    userStatus: row.user_status,
    status: row.status,
    selfieDone: row.selfie_done_at !== null,
    idDocumentDone: row.id_document_done_at !== null,
    submittedAt: row.submitted_at,
    reviewedAt: row.reviewed_at,
  }));
}

module.exports = {
  summary,
  revenue,
  listPayments,
  listUsers,
  listVerifications,
  listReports,
  updateReport,
  setSuspended,
};
