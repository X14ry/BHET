'use strict';

/**
 * Booking a session of an activity (docs/API.md -> Activities and bookings).
 *
 * - Free: CONFIRMED at once.
 * - WALLET: paid from the wallet in the same transaction, CONFIRMED.
 * - ESEWA: PENDING_PAYMENT, holding the place for 15 minutes while the
 *   payer is on eSewa; the payment's completion confirms it.
 *
 * The activity row is locked while the capacity is checked, so two people
 * can't take the last place together.
 */
const crypto = require('crypto');
const { pool, withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const payments = require('../payments/service');
const { lockSession, TAKES_A_PLACE } = require('./service');

const HOLD_MINUTES = 15;
const CANCEL_UNTIL_HOURS = 24;
const REFERENCE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

function newReference() {
  let code = '';
  for (let i = 0; i < 6; i += 1)
    code += REFERENCE_ALPHABET[crypto.randomInt(REFERENCE_ALPHABET.length)];
  return `BH-${code}`;
}

/** PENDING_PAYMENT whose hold ran out reads as CANCELLED (a late payment is refunded). */
function effectiveStatus(row) {
  if (row.status === 'PENDING_PAYMENT' && row.hold_expires_at <= new Date()) return 'EXPIRED';
  return row.status;
}

function canCancel(row) {
  const status = effectiveStatus(row);
  if (status === 'PENDING_PAYMENT') return true;
  return (
    status === 'CONFIRMED' &&
    row.starts_at.getTime() - Date.now() >= CANCEL_UNTIL_HOURS * 60 * 60_000
  );
}

const BOOKING_SELECT = `
  SELECT b.*, a.title, a.category, a.image_key, a.duration_minutes, a.host_name,
         v.name AS venue_name, ar.name AS area_name, ar.city AS area_city,
         p.id AS payment_id, p.method AS payment_method, p.status AS payment_status,
         p.provider_ref, p.transaction_uuid, p.completed_at AS paid_at
  FROM bookings b
  JOIN activities a ON a.id = b.activity_id
  JOIN venues v ON v.id = a.venue_id
  JOIN areas ar ON ar.id = v.area_id
  LEFT JOIN payments p ON p.id = (
    SELECT p2.id FROM payments p2 WHERE p2.booking_id = b.id ORDER BY p2.id DESC LIMIT 1)`;

function toDto(row, { detailed = false } = {}) {
  return {
    id: row.id,
    reference: row.reference,
    status: effectiveStatus(row),
    startsAt: row.starts_at,
    amountNpr: row.amount_npr,
    activity: {
      id: row.activity_id,
      title: row.title,
      category: row.category,
      imageKey: row.image_key,
      durationMinutes: row.duration_minutes,
      hostName: row.host_name,
    },
    venue: { name: row.venue_name, area: row.area_name, city: row.area_city },
    payment: row.payment_id
      ? {
          id: row.payment_id,
          method: row.payment_method,
          status: row.payment_status,
          ...(detailed && {
            providerRef: row.provider_ref,
            transactionUuid: row.transaction_uuid,
            paidAt: row.paid_at,
          }),
        }
      : null,
    canCancel: canCancel(row),
    // Cancelled by a moderator (a cancelled session, say), with the reason they gave
    cancelledByBhet: Boolean(row.cancelled_by_admin),
    cancelReason: row.cancel_reason,
    createdAt: row.created_at,
    ...(detailed && {
      attendeeName: row.attendee_name,
      contactPhone: row.contact_phone,
      notes: row.notes,
      confirmedAt: row.confirmed_at,
      cancelledAt: row.cancelled_at,
      holdExpiresAt: row.hold_expires_at,
    }),
  };
}

async function findOwn(userId, bookingId, db = pool) {
  const [rows] = await db.query(`${BOOKING_SELECT} WHERE b.id = ? AND b.user_id = ?`, [
    bookingId,
    userId,
  ]);
  if (!rows[0]) throw ApiError.notFound('Booking not found', 'BOOKING_NOT_FOUND');
  return rows[0];
}

/** POST /activities/:id/bookings */
async function create(userId, activityId, { startsAt, attendeeName, contactPhone, notes, method }) {
  const start = new Date(startsAt);
  const outcome = await withTransaction(
    async (db) => {
      const { activity, spotsLeft } = await lockSession(activityId, start, db);
      const [mine] = await db.query(
        `SELECT b.id FROM bookings b
         WHERE b.user_id = ? AND b.activity_id = ? AND b.starts_at = ? AND ${TAKES_A_PLACE}`,
        [userId, activityId, start],
      );
      if (mine[0]) {
        throw ApiError.conflict('You already have a place in this session', 'ALREADY_BOOKED');
      }
      if (spotsLeft <= 0) throw ApiError.conflict('This session is full', 'SESSION_FULL');

      const price = activity.price_npr;
      const free = price === 0;
      if (free !== (method === 'FREE')) {
        throw ApiError.unprocessable(
          free ? 'This activity is free: use method FREE' : 'Choose WALLET or ESEWA to pay',
          'INVALID_PAYMENT_METHOD',
        );
      }
      const pending = method === 'ESEWA';
      let bookingId;
      for (let attempt = 0; ; attempt += 1) {
        try {
          const [result] = await db.query(
            `INSERT INTO bookings (reference, user_id, activity_id, starts_at, status, attendee_name,
                                   contact_phone, notes, amount_npr, hold_expires_at, confirmed_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?,
                     ${pending ? `CURRENT_TIMESTAMP(3) + INTERVAL ${HOLD_MINUTES} MINUTE` : 'NULL'},
                     ${pending ? 'NULL' : 'CURRENT_TIMESTAMP(3)'})`,
            [
              newReference(),
              userId,
              activityId,
              start,
              pending ? 'PENDING_PAYMENT' : 'CONFIRMED',
              attendeeName,
              contactPhone ?? null,
              notes ?? null,
              price,
            ],
          );
          bookingId = result.insertId;
          break;
        } catch (err) {
          if (err.code !== 'ER_DUP_ENTRY' || attempt >= 4) throw err; // reference clash: retry
        }
      }
      if (method === 'WALLET') {
        await payments.payFromWallet(
          { userId, bookingId, amountNpr: price, description: `Booking: ${activity.title}` },
          db,
        );
      }
      const esewa = pending
        ? await payments.startEsewa({ userId, purpose: 'BOOKING', bookingId, amountNpr: price }, db)
        : null;
      return { bookingId, checkout: esewa?.checkout ?? null };
    },
    { isolation: 'READ COMMITTED' },
  );
  const booking = toDto(await findOwn(userId, outcome.bookingId), { detailed: true });
  return { booking, checkout: outcome.checkout };
}

/** GET /me/bookings: newest session first. */
async function list(userId) {
  const [rows] = await pool.query(
    `${BOOKING_SELECT} WHERE b.user_id = ? ORDER BY b.starts_at DESC, b.id DESC LIMIT 100`,
    [userId],
  );
  return rows.map((r) => toDto(r));
}

/** GET /me/bookings/:id */
async function get(userId, bookingId) {
  return toDto(await findOwn(userId, bookingId), { detailed: true });
}

/**
 * POST /me/bookings/:id/cancel: a pending one any time; a confirmed one up
 * to 24 hours before it starts, refunded to the wallet.
 */
async function cancel(userId, bookingId) {
  await withTransaction(async (db) => {
    const [rows] = await db.query(
      `SELECT b.*, a.title FROM bookings b JOIN activities a ON a.id = b.activity_id
       WHERE b.id = ? AND b.user_id = ? FOR UPDATE`,
      [bookingId, userId],
    );
    const booking = rows[0];
    if (!booking) throw ApiError.notFound('Booking not found', 'BOOKING_NOT_FOUND');
    if (!canCancel(booking)) {
      throw ApiError.conflict(
        `Bookings can be cancelled up to ${CANCEL_UNTIL_HOURS} hours before they start`,
        'CANNOT_CANCEL',
      );
    }
    await db.query(
      `UPDATE bookings SET status = 'CANCELLED', cancelled_at = CURRENT_TIMESTAMP(3) WHERE id = ?`,
      [booking.id],
    );
    if (booking.status === 'CONFIRMED') {
      await payments.refundToWallet(
        {
          userId,
          bookingId: booking.id,
          amountNpr: booking.amount_npr,
          description: `Refund: ${booking.title} (cancelled)`,
        },
        db,
      );
    }
  });
  return get(userId, bookingId);
}

/** For "export my data". */
async function forExport(userId) {
  return (await list(userId)).map((b) => ({ ...b, canCancel: undefined }));
}

module.exports = { HOLD_MINUTES, CANCEL_UNTIL_HOURS, create, list, get, cancel, forExport };
