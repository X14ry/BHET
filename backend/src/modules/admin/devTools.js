'use strict';

/**
 * Developer tools for the admin panel (docs/API.md -> Admin -> Developer
 * tools). NOT IN PRODUCTION: with NODE_ENV=production every /admin/dev route
 * answers 404, as if it did not exist.
 *
 * They exist to try the booking and session flows without a phone or real
 * money: fill a session with demo attendees, give an account simulated wallet
 * money, and remove the demo attendees again. Everything goes through the
 * real booking and payment code; money they add is a simulated eSewa top-up
 * (providerRef "SIMULATED"), which the revenue report already counts apart.
 *
 * Demo attendees are accounts with emails `dev.attendee.*@example.test` and
 * no profile, so they never appear in discovery and can't sign in.
 */
const crypto = require('crypto');
const { env } = require('../../config/env');
const { pool, withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const esewa = require('../payments/esewa');
const pushService = require('../../services/push');
const payments = require('../payments/service');
const bookings = require('../activities/bookings');
const { upcomingSessions } = require('../activities/sessions');

const DEMO_EMAIL_LIKE = 'dev.attendee.%@example.test';

/** Read on every request (tests switch it off to check production). */
function enabled() {
  return env.NODE_ENV !== 'production';
}

/** GET /admin/dev/status */
async function status() {
  const [[{ n }]] = await pool.query('SELECT COUNT(*) AS n FROM users WHERE email LIKE ?', [
    DEMO_EMAIL_LIKE,
  ]);
  return {
    environment: env.NODE_ENV,
    esewaMode: esewa.isTestMode() ? 'TEST' : 'LIVE',
    pushEnabled: pushService.isEnabled(),
    devOtpInResponses: env.NODE_ENV === 'development',
    demoAttendees: n,
  };
}

async function makeAttendee(n) {
  const email = `dev.attendee.${Date.now().toString(36)}.${crypto.randomBytes(3).toString('hex')}@example.test`;
  const [result] = await pool.query(
    `INSERT INTO users (email, password_hash, date_of_birth, email_verified)
     VALUES (?, 'dev-tools-no-login', '1998-01-01', 1)`,
    [email],
  );
  return { userId: result.insertId, name: `Test attendee ${n}` };
}

/** A completed simulated eSewa top-up, through the real payment code. */
async function creditWallet(userId, amountNpr) {
  const { payment } = await payments.topUp(userId, amountNpr);
  await payments.finalize(payment.id, 'SIMULATED');
}

/**
 * POST /admin/dev/activities/:id/demo-bookings { startsAt?, count, holds }:
 * `count` confirmed places (free, or paid from a simulated wallet top-up) and
 * `holds` eSewa holds waiting for payment, in one session (default: the next
 * one that is not cancelled). Stops early when the session is full.
 */
async function demoBookings(activityId, { startsAt, count, holds }) {
  const [rows] = await pool.query('SELECT id, price_npr FROM activities WHERE id = ?', [
    activityId,
  ]);
  const activity = rows[0];
  if (!activity) throw ApiError.notFound('Activity not found', 'ACTIVITY_NOT_FOUND');
  if (holds > 0 && activity.price_npr === 0) {
    throw ApiError.unprocessable('A free activity has no payment holds', 'NO_HOLDS_WHEN_FREE');
  }
  if (count + holds === 0) {
    throw ApiError.unprocessable('Ask for at least one booking', 'NOTHING_TO_BOOK');
  }
  let session = startsAt;
  if (!session) {
    const [schedules] = await pool.query(
      `SELECT weekday, TIME_FORMAT(start_time, '%H:%i:%s') AS start_time
       FROM activity_schedules WHERE activity_id = ?`,
      [activityId],
    );
    const [cancelled] = await pool.query(
      `SELECT starts_at FROM activity_session_cancellations
       WHERE activity_id = ? AND starts_at >= CURRENT_TIMESTAMP(3)`,
      [activityId],
    );
    const skip = new Set(cancelled.map((r) => r.starts_at.getTime()));
    session = upcomingSessions(schedules).find((at) => !skip.has(at.getTime()));
    if (!session)
      throw ApiError.unprocessable('This activity has no upcoming sessions', 'INVALID_SESSION');
  }

  const attendees = [];
  let stoppedBecause = null;
  for (let i = 0; i < count + holds; i += 1) {
    const hold = i >= count;
    const { userId, name } = await makeAttendee(i + 1);
    let method = 'FREE';
    if (activity.price_npr > 0 && hold) method = 'ESEWA';
    else if (activity.price_npr > 0) {
      method = 'WALLET';
      await creditWallet(userId, Math.max(activity.price_npr, payments.TOP_UP_MIN_NPR));
    }
    try {
      const { booking } = await bookings.create(userId, activityId, {
        startsAt: session.toISOString(),
        attendeeName: name,
        contactPhone: null,
        notes: 'Created by the developer tools',
        method,
      });
      attendees.push({
        userId,
        bookingId: booking.id,
        reference: booking.reference,
        status: booking.status,
      });
    } catch (err) {
      await pool.query('DELETE FROM users WHERE id = ?', [userId]); // not needed after all
      if (err instanceof ApiError && err.code === 'SESSION_FULL') {
        stoppedBecause = 'SESSION_FULL';
        break;
      }
      throw err;
    }
  }
  return {
    activityId,
    startsAt: session,
    confirmed: attendees.filter((a) => a.status === 'CONFIRMED').length,
    holding: attendees.filter((a) => a.status === 'PENDING_PAYMENT').length,
    stoppedBecause,
    attendees,
  };
}

/** POST /admin/dev/wallet-credit { userId, amountNpr } */
async function walletCredit({ userId, amountNpr }) {
  const [rows] = await pool.query("SELECT id FROM users WHERE id = ? AND status <> 'DELETED'", [
    userId,
  ]);
  if (!rows[0]) throw ApiError.notFound('User not found', 'USER_NOT_FOUND');
  await creditWallet(userId, amountNpr);
  return { userId, creditedNpr: amountNpr, balanceNpr: (await payments.wallet(userId)).balanceNpr };
}

/** DELETE /admin/dev/demo-attendees: removes them with their bookings, payments and wallets. */
async function removeDemoAttendees() {
  return withTransaction(async (db) => {
    const [result] = await db.query('DELETE FROM users WHERE email LIKE ?', [DEMO_EMAIL_LIKE]);
    return { deleted: result.affectedRows };
  });
}

module.exports = {
  DEMO_EMAIL_LIKE,
  enabled,
  status,
  demoBookings,
  walletCredit,
  removeDemoAttendees,
};
