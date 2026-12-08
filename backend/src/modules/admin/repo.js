'use strict';

const { pool } = require('../../config/db');

/** Moderation queue, newest first (or one report by `id`). Index: idx_reports_status_created. */
async function listReports({ id, status, limit, beforeId }, db = pool) {
  const where = [];
  const params = [];
  if (id) {
    where.push('r.id = ?');
    params.push(id);
  }
  if (status) {
    where.push('r.status = ?');
    params.push(status);
  }
  if (beforeId) {
    where.push('r.id < ?');
    params.push(beforeId);
  }
  params.push(limit);
  const [rows] = await db.query(
    `SELECT r.id, r.reason, r.details, r.status, r.connection_id, r.created_at,
            r.reviewed_by, r.reviewed_at,
            r.reporter_id, rp.display_name AS reporter_name,
            r.reported_id, rd.display_name AS reported_name,
            ru.email AS reported_email, ru.status AS reported_status,
            (SELECT COUNT(*) FROM reports r2 WHERE r2.reported_id = r.reported_id) AS reports_against_user
     FROM reports r
     LEFT JOIN profiles rp ON rp.user_id = r.reporter_id
     LEFT JOIN profiles rd ON rd.user_id = r.reported_id
     LEFT JOIN users ru ON ru.id = r.reported_id
     ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY r.id DESC LIMIT ?`,
    params,
  );
  return rows;
}

async function findReport(id, db = pool) {
  const [rows] = await db.query('SELECT id, status FROM reports WHERE id = ? FOR UPDATE', [id]);
  return rows[0] || null;
}

async function setReportStatus(id, status, reviewerId, db = pool) {
  await db.query(
    'UPDATE reports SET status = ?, reviewed_by = ?, reviewed_at = CURRENT_TIMESTAMP(3) WHERE id = ?',
    [status, reviewerId, id],
  );
}

async function findUserForUpdate(id, db) {
  const [rows] = await db.query('SELECT id, role, status FROM users WHERE id = ? FOR UPDATE', [id]);
  return rows[0] || null;
}

async function setUserStatus(id, status, db) {
  await db.query('UPDATE users SET status = ? WHERE id = ?', [status, id]);
}

/** The user's ACTIVE connections (their partners' apps should drop them while suspended). */
async function activeConnections(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT id, IF(user_a_id = ?, user_b_id, user_a_id) AS other_id FROM connections
     WHERE (user_a_id = ? OR user_b_id = ?) AND status = 'ACTIVE'`,
    [userId, userId, userId],
  );
  return rows;
}

/** Counts for the admin dashboard. */
async function summary(db = pool) {
  const [[row]] = await db.query(
    `SELECT
       (SELECT COUNT(*) FROM reports WHERE status = 'OPEN') AS open_reports,
       (SELECT COUNT(*) FROM reports WHERE status = 'REVIEWING') AS reviewing_reports,
       (SELECT COUNT(*) FROM identity_verifications WHERE status = 'PENDING') AS pending_verifications,
       (SELECT COUNT(*) FROM users WHERE status = 'ACTIVE') AS active_users,
       (SELECT COUNT(*) FROM users WHERE status = 'SUSPENDED') AS suspended_users,
       (SELECT COALESCE(SUM(amount_npr), 0) FROM payments
          WHERE status = 'COMPLETE' AND method = 'ESEWA') AS esewa_in`,
  );
  return row;
}

/** `%`, `_` and `\` are literal in a search, not wildcards. */
const likeLiteral = (text) => `%${text.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;

/** Accounts (never deleted ones), newest first; `q` = email, name or exact id. */
async function listUsers({ q, status, limit, beforeId }, db = pool) {
  const where = ["u.status <> 'DELETED'"];
  const params = [];
  if (q) {
    const byId = /^\d+$/.test(q) ? ' OR u.id = ?' : '';
    where.push(`(u.email LIKE ? OR p.display_name LIKE ?${byId})`);
    params.push(likeLiteral(q), likeLiteral(q));
    if (byId) params.push(Number(q));
  }
  if (status) {
    where.push('u.status = ?');
    params.push(status);
  }
  if (beforeId) {
    where.push('u.id < ?');
    params.push(beforeId);
  }
  params.push(limit);
  const [rows] = await db.query(
    `SELECT u.id, u.email, u.role, u.status, u.email_verified, u.created_at, u.last_active_at,
            p.display_name, COALESCE(iv.status, 'NOT_STARTED') AS verification_status,
            (SELECT COUNT(*) FROM reports r WHERE r.reported_id = u.id) AS reports_against_user
     FROM users u
     LEFT JOIN profiles p ON p.user_id = u.id
     LEFT JOIN identity_verifications iv ON iv.user_id = u.id
     WHERE ${where.join(' AND ')}
     ORDER BY u.id DESC LIMIT ?`,
    params,
  );
  return rows;
}

/** Verifications in one status; the PENDING queue is oldest first (first come, first served). */
async function listVerifications({ status, limit }, db = pool) {
  const order = status === 'PENDING' ? 'iv.submitted_at ASC' : 'iv.reviewed_at DESC';
  const [rows] = await db.query(
    `SELECT iv.user_id, iv.status, iv.selfie_done_at, iv.id_document_done_at, iv.submitted_at,
            iv.reviewed_at, u.email, u.status AS user_status, p.display_name
     FROM identity_verifications iv
     JOIN users u ON u.id = iv.user_id AND u.status <> 'DELETED'
     LEFT JOIN profiles p ON p.user_id = iv.user_id
     WHERE iv.status = ?
     ORDER BY ${order}, iv.user_id ASC LIMIT ?`,
    [status, limit],
  );
  return rows;
}

/** ` AND column >= ? AND column < ?` for the ends of a { from, to } range that are set. */
function inRange(column, { from, to }, params) {
  let sql = '';
  if (from) {
    sql += ` AND ${column} >= ?`;
    params.push(from);
  }
  if (to) {
    sql += ` AND ${column} < ?`;
    params.push(to);
  }
  return sql;
}

/**
 * Money in a date range: completed payments by completed_at, refunds by
 * created_at. The wallet balance held is always "now". Sums come back as
 * DECIMAL strings.
 */
async function revenueTotals(range, db = pool) {
  const payParams = [];
  const paid = inRange('completed_at', range, payParams);
  const [[pay]] = await db.query(
    `SELECT
       COALESCE(SUM(method = 'ESEWA'), 0) AS esewa_count,
       COALESCE(SUM(IF(method = 'ESEWA', amount_npr, 0)), 0) AS esewa_in,
       COALESCE(SUM(IF(method = 'ESEWA' AND purpose = 'BOOKING', amount_npr, 0)), 0) AS esewa_bookings,
       COALESCE(SUM(IF(method = 'ESEWA' AND purpose = 'TOP_UP', amount_npr, 0)), 0) AS esewa_top_ups,
       COALESCE(SUM(IF(method = 'ESEWA' AND provider_ref = 'SIMULATED', amount_npr, 0)), 0) AS simulated,
       COALESCE(SUM(purpose = 'BOOKING'), 0) AS event_count,
       COALESCE(SUM(IF(purpose = 'BOOKING', amount_npr, 0)), 0) AS event_gross,
       COALESCE(SUM(IF(purpose = 'BOOKING' AND method = 'WALLET', amount_npr, 0)), 0) AS event_wallet
     FROM payments WHERE status = 'COMPLETE'${paid}`,
    payParams,
  );
  const refundParams = [];
  const refunded = inRange('created_at', range, refundParams);
  const [[wallet]] = await db.query(
    `SELECT
       COALESCE(SUM(CASE WHEN type = 'REFUND'${refunded} THEN amount_npr ELSE 0 END), 0) AS refunded,
       COALESCE(SUM(amount_npr), 0) AS wallet_held
     FROM wallet_transactions`,
    refundParams,
  );
  return { ...pay, ...wallet };
}

/** Every activity (sold or not) with what was paid for it in the range, best seller first. */
async function revenueByActivity(range, db = pool) {
  const params = [];
  const paid = inRange('p.completed_at', range, params);
  const refunded = inRange('w.created_at', range, params);
  const [rows] = await db.query(
    `SELECT a.id, a.title, a.category, a.price_npr, a.is_active,
            COALESCE(s.paid_bookings, 0) AS paid_bookings, COALESCE(s.payers, 0) AS payers,
            COALESCE(s.gross, 0) AS gross, COALESCE(r.refunded, 0) AS refunded
     FROM activities a
     LEFT JOIN (
       SELECT b.activity_id, COUNT(*) AS paid_bookings, COUNT(DISTINCT p.user_id) AS payers,
              SUM(p.amount_npr) AS gross
       FROM payments p JOIN bookings b ON b.id = p.booking_id
       WHERE p.status = 'COMPLETE' AND p.purpose = 'BOOKING'${paid}
       GROUP BY b.activity_id
     ) s ON s.activity_id = a.id
     LEFT JOIN (
       SELECT b.activity_id, SUM(w.amount_npr) AS refunded
       FROM wallet_transactions w JOIN bookings b ON b.id = w.booking_id
       WHERE w.type = 'REFUND'${refunded}
       GROUP BY b.activity_id
     ) r ON r.activity_id = a.id
     ORDER BY COALESCE(s.gross, 0) - COALESCE(r.refunded, 0) DESC, a.title ASC`,
    params,
  );
  return rows;
}

/**
 * Payments newest first, with who paid and, for a booking, which activity.
 * The range is on completed_at (created_at while not complete).
 */
async function listPayments(
  { q, activityId, purpose, method, status, from, to, limit, beforeId },
  db = pool,
) {
  const where = [];
  const params = [];
  if (q) {
    const byId = /^\d+$/.test(q) ? ' OR p.user_id = ?' : '';
    where.push(`(u.email LIKE ? OR pr.display_name LIKE ? OR b.reference = ?${byId})`);
    params.push(likeLiteral(q), likeLiteral(q), q.toUpperCase());
    if (byId) params.push(Number(q));
  }
  for (const [column, value] of [
    ['b.activity_id', activityId],
    ['p.purpose', purpose],
    ['p.method', method],
    ['p.status', status],
  ]) {
    if (value) {
      where.push(`${column} = ?`);
      params.push(value);
    }
  }
  const range = inRange('COALESCE(p.completed_at, p.created_at)', { from, to }, params);
  if (range) where.push(range.replace(/^ AND /, ''));
  if (beforeId) {
    where.push('p.id < ?');
    params.push(beforeId);
  }
  params.push(limit);
  const [rows] = await db.query(
    `SELECT p.id, p.purpose, p.method, p.amount_npr, p.status, p.provider_ref, p.transaction_uuid,
            p.created_at, p.completed_at,
            p.user_id, u.email, u.status AS user_status, pr.display_name,
            b.id AS booking_id, b.reference, b.status AS booking_status, b.starts_at,
            b.attendee_name, a.id AS activity_id, a.title AS activity_title,
            (SELECT COALESCE(SUM(w.amount_npr), 0) FROM wallet_transactions w
             WHERE w.type = 'REFUND' AND w.booking_id = p.booking_id) AS refunded
     FROM payments p
     JOIN users u ON u.id = p.user_id
     LEFT JOIN profiles pr ON pr.user_id = p.user_id
     LEFT JOIN bookings b ON b.id = p.booking_id
     LEFT JOIN activities a ON a.id = b.activity_id
     ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY p.id DESC LIMIT ?`,
    params,
  );
  return rows;
}

module.exports = {
  summary,
  revenueTotals,
  revenueByActivity,
  listPayments,
  listUsers,
  listVerifications,
  listReports,
  findReport,
  setReportStatus,
  findUserForUpdate,
  setUserStatus,
  activeConnections,
};
