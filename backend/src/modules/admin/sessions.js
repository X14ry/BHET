'use strict';

/**
 * Session management for moderators (docs/API.md -> Admin -> Sessions and
 * bookings): who booked a session, cancelling a whole session or a single
 * booking with a refund, and reopening a cancelled session.
 *
 * Cancelling locks the activity row (the lock every booking takes) and then
 * the bookings, so no place can be taken or confirmed halfway through. Every
 * place still held is cancelled, including eSewa holds whose time ran out:
 * if such a payment completes later, payments.finalize() sees the booking is
 * cancelled and refunds it to the wallet. Confirmed places are refunded in
 * full to the wallet at once, even inside the 24-hour window people
 * themselves can't cancel in. The people affected get an in-app
 * notification, a push (when Firebase is on) and a live `booking:cancelled`.
 */
const { pool, withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const { nepalDate, fromNepal } = require('../../utils/nepalTime');
const hub = require('../../sockets/hub');
const feed = require('../notifications/feed');
const pushes = require('../notifications/push');
const payments = require('../payments/service');
const {
  sessionsBetween,
  bookingWindowEnd,
  onSchedule,
  BOOKING_CUTOFF_MS,
} = require('../activities/sessions');

const activityNotFound = () => ApiError.notFound('Activity not found', 'ACTIVITY_NOT_FOUND');
const alreadyStarted = () =>
  ApiError.conflict('This session has already started', 'SESSION_ALREADY_STARTED');

async function findActivity(id, db, { lock = false } = {}) {
  const [rows] = await db.query(
    `SELECT id, title, capacity, price_npr, is_active FROM activities WHERE id = ?${
      lock ? ' FOR UPDATE' : ''
    }`,
    [id],
  );
  if (!rows[0]) throw activityNotFound();
  return rows[0];
}

async function schedulesOf(activityId, db) {
  const [rows] = await db.query(
    `SELECT weekday, TIME_FORMAT(start_time, '%H:%i:%s') AS start_time
     FROM activity_schedules WHERE activity_id = ?`,
    [activityId],
  );
  return rows;
}

const key = (date) => date.getTime();

/**
 * GET /admin/activities/:id/sessions: every session from the start of today
 * (Nepal time) to the end of the booking window, plus any other session in
 * that range that has bookings or was cancelled.
 */
async function listSessions(activityId, now = new Date()) {
  const activity = await findActivity(activityId, pool);
  const from = fromNepal(nepalDate(now), '00:00:00');
  const to = bookingWindowEnd(now);
  const [schedules, [counts], [cancellations]] = await Promise.all([
    schedulesOf(activityId, pool),
    pool.query(
      `SELECT starts_at,
              SUM(status = 'CONFIRMED') AS confirmed,
              SUM(status = 'PENDING_PAYMENT' AND hold_expires_at > CURRENT_TIMESTAMP(3)) AS holding,
              SUM(status = 'CANCELLED') AS cancelled
       FROM bookings WHERE activity_id = ? AND starts_at >= ? AND starts_at < ?
       GROUP BY starts_at`,
      [activityId, from, to],
    ),
    pool.query(
      `SELECT c.starts_at, c.reason, c.cancelled_at, c.cancelled_by, u.email AS cancelled_by_email
       FROM activity_session_cancellations c LEFT JOIN users u ON u.id = c.cancelled_by
       WHERE c.activity_id = ? AND c.starts_at >= ? AND c.starts_at < ?`,
      [activityId, from, to],
    ),
  ]);

  const scheduled = new Set(sessionsBetween(schedules, from, to).map(key));
  const byStart = new Map(counts.map((r) => [key(r.starts_at), r]));
  const cancelledAt = new Map(cancellations.map((r) => [key(r.starts_at), r]));
  const starts = [...new Set([...scheduled, ...byStart.keys(), ...cancelledAt.keys()])].sort(
    (a, b) => a - b,
  );

  const sessions = starts.map((ms) => {
    const row = byStart.get(ms);
    const cancellation = cancelledAt.get(ms);
    const confirmed = Number(row?.confirmed ?? 0);
    const holding = Number(row?.holding ?? 0);
    const taken = confirmed + holding;
    const started = ms <= now.getTime();
    let status;
    if (cancellation) status = 'CANCELLED';
    else if (started) status = 'STARTED';
    else if (taken >= activity.capacity) status = 'FULL';
    else if (!scheduled.has(ms) || ms - now.getTime() < BOOKING_CUTOFF_MS) status = 'CLOSED';
    else status = 'OPEN';
    return {
      startsAt: new Date(ms),
      status,
      onSchedule: scheduled.has(ms),
      capacity: activity.capacity,
      placesTaken: taken,
      confirmed,
      holding,
      cancelledBookings: Number(row?.cancelled ?? 0),
      cancellation: cancellation
        ? {
            reason: cancellation.reason,
            cancelledAt: cancellation.cancelled_at,
            cancelledBy: cancellation.cancelled_by
              ? { userId: cancellation.cancelled_by, email: cancellation.cancelled_by_email }
              : null,
          }
        : null,
      canCancel: !cancellation && !started,
      canReopen: Boolean(cancellation) && !started,
    };
  });

  return {
    activity: {
      id: activity.id,
      title: activity.title,
      capacity: activity.capacity,
      priceNpr: activity.price_npr,
      isActive: Boolean(activity.is_active),
    },
    sessions,
  };
}

const BOOKING_SELECT = `
  SELECT b.id, b.reference, b.activity_id, b.starts_at, b.status, b.attendee_name, b.contact_phone,
         b.notes, b.amount_npr, b.hold_expires_at, b.confirmed_at, b.cancelled_at,
         b.cancelled_by_admin, b.cancel_reason, b.created_at,
         b.user_id, u.email, u.status AS user_status, pr.display_name,
         p.id AS payment_id, p.method AS payment_method, p.status AS payment_status,
         p.provider_ref,
         (SELECT COALESCE(SUM(w.amount_npr), 0) FROM wallet_transactions w
          WHERE w.type = 'REFUND' AND w.booking_id = b.id) AS refunded
  FROM bookings b
  JOIN users u ON u.id = b.user_id
  LEFT JOIN profiles pr ON pr.user_id = b.user_id
  LEFT JOIN payments p ON p.id = (
    SELECT p2.id FROM payments p2 WHERE p2.booking_id = b.id ORDER BY p2.id DESC LIMIT 1)`;

function toBookingDto(row) {
  const expired = row.status === 'PENDING_PAYMENT' && row.hold_expires_at <= new Date();
  return {
    id: row.id,
    reference: row.reference,
    activityId: row.activity_id,
    startsAt: row.starts_at,
    status: expired ? 'EXPIRED' : row.status,
    attendeeName: row.attendee_name,
    contactPhone: row.contact_phone,
    notes: row.notes,
    amountNpr: row.amount_npr,
    refundedNpr: Number(row.refunded),
    user: {
      userId: row.user_id,
      displayName: row.display_name,
      email: row.email,
      status: row.user_status,
    },
    payment: row.payment_id
      ? {
          id: row.payment_id,
          method: row.payment_method,
          status: row.payment_status,
          simulated: row.provider_ref === 'SIMULATED',
        }
      : null,
    holdExpiresAt: row.hold_expires_at,
    confirmedAt: row.confirmed_at,
    cancelledAt: row.cancelled_at,
    cancelledByBhet: Boolean(row.cancelled_by_admin),
    cancelReason: row.cancel_reason,
    createdAt: row.created_at,
    canCancel: row.status === 'CONFIRMED' || row.status === 'PENDING_PAYMENT',
  };
}

/** GET /admin/activities/:id/bookings?startsAt=: everyone who booked one session. */
async function sessionBookings(activityId, startsAt) {
  await findActivity(activityId, pool);
  const [rows] = await pool.query(
    `${BOOKING_SELECT} WHERE b.activity_id = ? AND b.starts_at = ? ORDER BY b.created_at, b.id`,
    [activityId, startsAt],
  );
  return rows.map(toBookingDto);
}

/**
 * Inside a transaction: cancels the bookings matching `where` that still hold
 * a place (CONFIRMED or PENDING_PAYMENT) and refunds the confirmed ones.
 * Returns `[{ userId, bookingId, refundedNpr, notify }]`; `notify` is false
 * for eSewa holds that had already run out (the person already saw them lapse).
 */
async function cancelPlaces(db, where, params, reason) {
  const [rows] = await db.query(
    `SELECT b.id, b.user_id, b.status, b.amount_npr, b.hold_expires_at, a.title
     FROM bookings b JOIN activities a ON a.id = b.activity_id
     WHERE ${where} AND b.status IN ('CONFIRMED', 'PENDING_PAYMENT')
     ORDER BY b.id FOR UPDATE`,
    params,
  );
  const now = new Date();
  const cancelled = [];
  for (const b of rows) {
    await db.query(
      `UPDATE bookings SET status = 'CANCELLED', cancelled_at = CURRENT_TIMESTAMP(3),
              cancelled_by_admin = 1, cancel_reason = ?
       WHERE id = ?`,
      [reason ?? null, b.id],
    );
    const refundedNpr = b.status === 'CONFIRMED' ? b.amount_npr : 0;
    if (refundedNpr > 0) {
      await payments.refundToWallet(
        {
          userId: b.user_id,
          bookingId: b.id,
          amountNpr: refundedNpr,
          description: `Refund: ${b.title} (cancelled by BHET)`,
        },
        db,
      );
    }
    cancelled.push({
      userId: b.user_id,
      bookingId: b.id,
      refundedNpr,
      notify: b.status === 'CONFIRMED' || b.hold_expires_at > now,
    });
  }
  return cancelled;
}

/** After the commit: tell everyone whose place was cancelled. */
async function notify(cancelled) {
  const targets = cancelled.filter((c) => c.notify);
  await feed.recordBookingsCancelled(targets);
  for (const { userId, bookingId, refundedNpr } of targets) {
    hub.emitToUsers([userId], 'booking:cancelled', { bookingId, refundedNpr });
  }
  pushes.bookingsCancelled(targets); // background; never rejects
}

/** POST /admin/activities/:id/sessions/cancel { startsAt, reason } */
async function cancelSession(adminId, activityId, { startsAt, reason }) {
  if (startsAt <= new Date()) throw alreadyStarted();
  const cancelled = await withTransaction(
    async (db) => {
      await findActivity(activityId, db, { lock: true });
      const [[{ n }]] = await db.query(
        'SELECT COUNT(*) AS n FROM bookings WHERE activity_id = ? AND starts_at = ?',
        [activityId, startsAt],
      );
      if (n === 0 && !onSchedule(await schedulesOf(activityId, db), startsAt)) {
        throw ApiError.unprocessable(
          "That time is not one of this activity's sessions",
          'INVALID_SESSION',
        );
      }
      try {
        await db.query(
          `INSERT INTO activity_session_cancellations (activity_id, starts_at, reason, cancelled_by)
           VALUES (?, ?, ?, ?)`,
          [activityId, startsAt, reason ?? null, adminId],
        );
      } catch (err) {
        if (err.code === 'ER_DUP_ENTRY') {
          throw ApiError.conflict('This session is already cancelled', 'SESSION_ALREADY_CANCELLED');
        }
        throw err;
      }
      const places = await cancelPlaces(
        db,
        'b.activity_id = ? AND b.starts_at = ?',
        [activityId, startsAt],
        reason,
      );
      await logAudit(
        {
          actorId: adminId,
          action: AUDIT_ACTIONS.SESSION_CANCEL,
          entity: 'activity',
          entityId: activityId,
        },
        db,
      );
      return places;
    },
    { isolation: 'READ COMMITTED' },
  );
  await notify(cancelled);
  return {
    activityId,
    startsAt,
    reason: reason ?? null,
    cancelledBookings: cancelled.length,
    notified: cancelled.filter((c) => c.notify).length,
    refundedNpr: cancelled.reduce((sum, c) => sum + c.refundedNpr, 0),
  };
}

/** POST /admin/activities/:id/sessions/reopen { startsAt }: bookable again; cancelled places stay cancelled. */
async function reopenSession(adminId, activityId, { startsAt }) {
  if (startsAt <= new Date()) throw alreadyStarted();
  await withTransaction(async (db) => {
    await findActivity(activityId, db, { lock: true });
    const [result] = await db.query(
      'DELETE FROM activity_session_cancellations WHERE activity_id = ? AND starts_at = ?',
      [activityId, startsAt],
    );
    if (result.affectedRows === 0) {
      throw ApiError.notFound('This session is not cancelled', 'SESSION_NOT_CANCELLED');
    }
    await logAudit(
      {
        actorId: adminId,
        action: AUDIT_ACTIONS.SESSION_REOPEN,
        entity: 'activity',
        entityId: activityId,
      },
      db,
    );
  });
  return { activityId, startsAt, reopened: true };
}

/** POST /admin/bookings/:id/cancel { reason }: one booking, refunded if it was paid. */
async function cancelBooking(adminId, bookingId, { reason }) {
  const cancelled = await withTransaction(
    async (db) => {
      const [rows] = await db.query('SELECT id, activity_id, status FROM bookings WHERE id = ?', [
        bookingId,
      ]);
      if (!rows[0]) throw ApiError.notFound('Booking not found', 'BOOKING_NOT_FOUND');
      // Same lock order as a booking: the activity first, then the booking.
      await findActivity(rows[0].activity_id, db, { lock: true });
      const places = await cancelPlaces(db, 'b.id = ?', [bookingId], reason);
      if (places.length === 0) {
        throw ApiError.conflict('This booking is already cancelled', 'BOOKING_ALREADY_CANCELLED');
      }
      await logAudit(
        {
          actorId: adminId,
          action: AUDIT_ACTIONS.BOOKING_CANCEL,
          entity: 'booking',
          entityId: bookingId,
        },
        db,
      );
      return places;
    },
    { isolation: 'READ COMMITTED' },
  );
  await notify(cancelled);
  const [rows] = await pool.query(`${BOOKING_SELECT} WHERE b.id = ?`, [bookingId]);
  return toBookingDto(rows[0]);
}

module.exports = { listSessions, sessionBookings, cancelSession, reopenSession, cancelBooking };
