'use strict';

/**
 * Payments and the wallet (docs/API.md -> Payments and wallet).
 *
 * A payment is one attempt to pay for a booking or a wallet top-up, by
 * eSewa or from the wallet. eSewa payments start PENDING and become
 * COMPLETE only after eSewa's status API says so (see esewa.js); then
 * finalize() confirms the booking or credits the wallet, once.
 *
 * The wallet is a ledger (wallet_transactions); its balance is the sum.
 * Every change that depends on the balance locks the user's row first.
 */
const crypto = require('crypto');
const { pool, withTransaction } = require('../../config/db');
const { env } = require('../../config/env');
const logger = require('../../config/logger');
const ApiError = require('../../utils/ApiError');
const esewa = require('./esewa');

const TOP_UP_MIN_NPR = 100;
const TOP_UP_MAX_NPR = 25_000;
const WALLET_HISTORY = 50;

/** Letters and digits only, as eSewa expects; unique per attempt. */
function newTransactionUuid() {
  return `BHET-${Date.now().toString(36)}-${crypto.randomBytes(4).toString('hex')}`;
}

function toPaymentDto(row) {
  return {
    id: row.id,
    purpose: row.purpose,
    bookingId: row.booking_id,
    method: row.method,
    amountNpr: row.amount_npr,
    status: row.status,
    transactionUuid: row.transaction_uuid,
    providerRef: row.provider_ref,
    completedAt: row.completed_at,
    createdAt: row.created_at,
  };
}

async function findPayment(id, db = pool, { lock = false } = {}) {
  const [rows] = await db.query(`SELECT * FROM payments WHERE id = ?${lock ? ' FOR UPDATE' : ''}`, [
    id,
  ]);
  return rows[0] || null;
}

async function balanceOf(userId, db = pool) {
  const [rows] = await db.query(
    'SELECT COALESCE(SUM(amount_npr), 0) AS balance FROM wallet_transactions WHERE user_id = ?',
    [userId],
  );
  return Number(rows[0].balance);
}

async function lockUser(userId, db) {
  await db.query('SELECT id FROM users WHERE id = ? FOR UPDATE', [userId]);
}

async function addWalletEntry(
  { userId, type, amountNpr, description, bookingId = null, paymentId = null },
  db,
) {
  await db.query(
    `INSERT INTO wallet_transactions (user_id, type, amount_npr, description, booking_id, payment_id)
     VALUES (?, ?, ?, ?, ?, ?)`,
    [userId, type, amountNpr, description, bookingId, paymentId],
  );
}

/** Inserts a payment row; returns its id. */
async function insertPayment({ userId, purpose, bookingId = null, method, amountNpr, status }, db) {
  const [result] = await db.query(
    `INSERT INTO payments (user_id, purpose, booking_id, method, amount_npr, status, transaction_uuid,
                           completed_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ${status === 'COMPLETE' ? 'CURRENT_TIMESTAMP(3)' : 'NULL'})`,
    [userId, purpose, bookingId, method, amountNpr, status, newTransactionUuid()],
  );
  return result.insertId;
}

/**
 * Inside a booking transaction: pays `amountNpr` from the wallet, or throws
 * 409 INSUFFICIENT_BALANCE. Returns the payment id.
 */
async function payFromWallet({ userId, bookingId, amountNpr, description }, db) {
  await lockUser(userId, db);
  if ((await balanceOf(userId, db)) < amountNpr) {
    throw ApiError.conflict(
      'Your wallet balance is too low. Top up or pay with eSewa.',
      'INSUFFICIENT_BALANCE',
    );
  }
  const paymentId = await insertPayment(
    { userId, purpose: 'BOOKING', bookingId, method: 'WALLET', amountNpr, status: 'COMPLETE' },
    db,
  );
  await addWalletEntry(
    { userId, type: 'PAYMENT', amountNpr: -amountNpr, description, bookingId, paymentId },
    db,
  );
  return paymentId;
}

/** Inside a transaction: a PENDING eSewa payment; returns { payment, checkout }. */
async function startEsewa({ userId, purpose, bookingId = null, amountNpr }, db) {
  const id = await insertPayment(
    { userId, purpose, bookingId, method: 'ESEWA', amountNpr, status: 'PENDING' },
    db,
  );
  const row = await findPayment(id, db);
  return {
    payment: toPaymentDto(row),
    checkout: esewa.checkout({ uuid: row.transaction_uuid, amountNpr }),
  };
}

/** Refunds a paid booking into the wallet (inside a transaction). */
async function refundToWallet({ userId, bookingId, amountNpr, description }, db) {
  if (amountNpr <= 0) return;
  await addWalletEntry({ userId, type: 'REFUND', amountNpr, description, bookingId }, db);
}

/**
 * Marks a PENDING eSewa payment COMPLETE and applies it, once: a top-up
 * credits the wallet; a booking is confirmed, or refunded to the wallet
 * when it was cancelled or its session filled up in the meantime.
 */
async function finalize(paymentId, refId) {
  return withTransaction(
    async (db) => {
      const payment = await findPayment(paymentId, db, { lock: true });
      if (!payment || payment.status === 'COMPLETE') return;
      await db.query(
        `UPDATE payments SET status = 'COMPLETE', provider_ref = ?, completed_at = CURRENT_TIMESTAMP(3)
         WHERE id = ?`,
        [refId, paymentId],
      );
      if (payment.purpose === 'TOP_UP') {
        await addWalletEntry(
          {
            userId: payment.user_id,
            type: 'TOP_UP',
            amountNpr: payment.amount_npr,
            description: 'Wallet top-up (eSewa)',
            paymentId,
          },
          db,
        );
        return;
      }
      const [bookings] = await db.query(
        `SELECT b.*, a.capacity, a.title FROM bookings b JOIN activities a ON a.id = b.activity_id
         WHERE b.id = ? FOR UPDATE`,
        [payment.booking_id],
      );
      const booking = bookings[0];
      if (!booking) return;
      let keep = booking.status === 'PENDING_PAYMENT';
      if (keep && booking.hold_expires_at <= new Date()) {
        // The hold ran out while the payer was on eSewa: keep the place only
        // if the session still has room.
        await db.query('SELECT id FROM activities WHERE id = ? FOR UPDATE', [booking.activity_id]);
        const [counts] = await db.query(
          `SELECT COUNT(*) AS taken FROM bookings
           WHERE activity_id = ? AND starts_at = ? AND id <> ? AND (status = 'CONFIRMED'
             OR (status = 'PENDING_PAYMENT' AND hold_expires_at > CURRENT_TIMESTAMP(3)))`,
          [booking.activity_id, booking.starts_at, booking.id],
        );
        keep = counts[0].taken < booking.capacity;
      }
      if (keep) {
        await db.query(
          `UPDATE bookings SET status = 'CONFIRMED', confirmed_at = CURRENT_TIMESTAMP(3),
                  hold_expires_at = NULL
           WHERE id = ?`,
          [booking.id],
        );
        return;
      }
      if (booking.status !== 'CANCELLED') {
        await db.query(
          `UPDATE bookings SET status = 'CANCELLED', cancelled_at = CURRENT_TIMESTAMP(3) WHERE id = ?`,
          [booking.id],
        );
      }
      await refundToWallet(
        {
          userId: booking.user_id,
          bookingId: booking.id,
          amountNpr: payment.amount_npr,
          description: `Refund: ${booking.title} (the place could not be kept)`,
        },
        db,
      );
    },
    { isolation: 'READ COMMITTED' },
  );
}

/** PENDING -> FAILED; a booking waiting for it is cancelled. */
async function markFailed(paymentId) {
  await withTransaction(async (db) => {
    const payment = await findPayment(paymentId, db, { lock: true });
    if (!payment || payment.status !== 'PENDING') return;
    await db.query(`UPDATE payments SET status = 'FAILED' WHERE id = ?`, [paymentId]);
    if (payment.booking_id) {
      await db.query(
        `UPDATE bookings SET status = 'CANCELLED', cancelled_at = CURRENT_TIMESTAMP(3)
         WHERE id = ? AND status = 'PENDING_PAYMENT'`,
        [payment.booking_id],
      );
    }
  });
}

/** eSewa statuses after which the payment can no longer complete. */
const GIVEN_UP = new Set(['NOT_FOUND', 'CANCELED', 'FULL_REFUND']);

/**
 * Asks eSewa about a PENDING payment and applies the answer. `failed` (the
 * payer came back through the failure URL) lets NOT_FOUND/CANCELED fail it;
 * otherwise those wait, as the payer may still be paying.
 */
async function reconcile(payment, { failed = false } = {}) {
  if (payment.status !== 'PENDING' || payment.method !== 'ESEWA') return;
  const result = await esewa.checkStatus({
    uuid: payment.transaction_uuid,
    amountNpr: payment.amount_npr,
  });
  if (result.status === 'COMPLETE') {
    if (result.totalNpr !== payment.amount_npr) {
      logger.error(
        { paymentId: payment.id, expected: payment.amount_npr, got: result.totalNpr },
        'eSewa amount does not match the payment',
      );
      throw ApiError.conflict('The paid amount does not match', 'PAYMENT_MISMATCH');
    }
    await finalize(payment.id, result.refId);
  } else if (failed && GIVEN_UP.has(result.status)) {
    await markFailed(payment.id);
  }
}

async function ownPayment(userId, paymentId) {
  const payment = await findPayment(paymentId);
  if (!payment || payment.user_id !== userId) {
    throw ApiError.notFound('Payment not found', 'PAYMENT_NOT_FOUND');
  }
  return payment;
}

/** GET /me/payments/:id */
async function get(userId, paymentId) {
  return toPaymentDto(await ownPayment(userId, paymentId));
}

/**
 * POST /me/payments/:id/verify { data?, outcome? }: the app calls this when
 * the eSewa page sends it back. `data` (from the success URL) must carry a
 * valid signature for this payment; the status API decides either way.
 */
async function verify(userId, paymentId, { data, outcome } = {}) {
  const payment = await ownPayment(userId, paymentId);
  if (data) {
    const returned = esewa.readReturnData(data);
    if (returned.uuid !== payment.transaction_uuid) {
      throw ApiError.badRequest('The payment confirmation is not valid', 'INVALID_PAYMENT_DATA');
    }
  }
  await reconcile(payment, { failed: outcome === 'failure' });
  return toPaymentDto(await findPayment(paymentId));
}

/**
 * POST /me/payments/:id/simulate: TEST MODE ONLY. Completes a PENDING eSewa
 * payment without eSewa, for demos when eSewa's sandbox is down. It goes
 * through finalize() like a real payment (booking confirmed or wallet
 * credited, once); providerRef is "SIMULATED" so it is never mistaken for
 * an eSewa payment. With ESEWA_ENV=live it is refused, whoever asks.
 */
async function simulate(userId, paymentId) {
  if (!esewa.isTestMode()) {
    throw ApiError.forbidden(
      'Simulated payments are only available in eSewa test mode',
      'PAYMENT_SIMULATION_DISABLED',
    );
  }
  const payment = await ownPayment(userId, paymentId);
  if (payment.method !== 'ESEWA' || payment.status === 'FAILED') {
    throw ApiError.conflict('This payment cannot be simulated', 'PAYMENT_NOT_PENDING');
  }
  if (payment.status === 'PENDING') {
    logger.info({ paymentId, userId }, 'eSewa payment simulated (test mode)');
    await finalize(payment.id, 'SIMULATED');
  }
  return toPaymentDto(await findPayment(paymentId));
}

/** GET /payments/esewa/success?data=: eSewa's redirect, without a session. */
async function handleSuccessRedirect(data) {
  const returned = esewa.readReturnData(data);
  const [rows] = await pool.query('SELECT * FROM payments WHERE transaction_uuid = ?', [
    returned.uuid,
  ]);
  if (!rows[0]) throw ApiError.notFound('Payment not found', 'PAYMENT_NOT_FOUND');
  await reconcile(rows[0]);
  return toPaymentDto(await findPayment(rows[0].id));
}

/** GET /me/wallet */
async function wallet(userId) {
  const [rows] = await pool.query(
    `SELECT id, type, amount_npr, description, booking_id, payment_id, created_at
     FROM wallet_transactions WHERE user_id = ? ORDER BY id DESC LIMIT ${WALLET_HISTORY}`,
    [userId],
  );
  return {
    balanceNpr: await balanceOf(userId),
    paymentMode: env.ESEWA.mode === 'test' ? 'TEST' : 'LIVE',
    transactions: rows.map((t) => ({
      id: t.id,
      type: t.type,
      amountNpr: t.amount_npr,
      description: t.description,
      bookingId: t.booking_id,
      paymentId: t.payment_id,
      createdAt: t.created_at,
    })),
  };
}

/** POST /me/wallet/top-up { amountNpr } */
async function topUp(userId, amountNpr) {
  return withTransaction((db) => startEsewa({ userId, purpose: 'TOP_UP', amountNpr }, db));
}

/** For "export my data". */
async function forExport(userId) {
  const [payments] = await pool.query(
    `SELECT id, purpose, booking_id, method, amount_npr, status, provider_ref, completed_at, created_at
     FROM payments WHERE user_id = ? ORDER BY id`,
    [userId],
  );
  const [ledger] = await pool.query(
    `SELECT type, amount_npr, description, booking_id, created_at
     FROM wallet_transactions WHERE user_id = ? ORDER BY id`,
    [userId],
  );
  return {
    payments: payments.map(toPaymentDto),
    walletTransactions: ledger.map((t) => ({
      type: t.type,
      amountNpr: t.amount_npr,
      description: t.description,
      bookingId: t.booking_id,
      createdAt: t.created_at,
    })),
    walletBalanceNpr: await balanceOf(userId),
  };
}

module.exports = {
  TOP_UP_MIN_NPR,
  TOP_UP_MAX_NPR,
  toPaymentDto,
  payFromWallet,
  startEsewa,
  refundToWallet,
  finalize,
  markFailed,
  reconcile,
  get,
  verify,
  simulate,
  handleSuccessRedirect,
  wallet,
  topUp,
  forExport,
};
