'use strict';

/**
 * eSewa ePay v2 (https://developer.esewa.com.np/pages/Epay, re-checked 2026-12-03).
 *
 * 1. checkout(): the signed form fields the app posts from a WebView to
 *    eSewa's form URL. The secret key never leaves the server.
 * 2. eSewa sends the payer back to our success URL with `?data=<base64 JSON>`;
 *    readReturnData() checks its HMAC signature.
 * 3. checkStatus() asks eSewa's status API. Only its COMPLETE (with the right
 *    amount) marks a payment paid, so a forged or replayed redirect can't.
 *
 * Signature: base64(HMAC-SHA256(secret, "f1=v1,f2=v2,...")) over the fields
 * named in signed_field_names, in that order. Checked against eSewa's
 * sandbox on 2026-12-01 (a wrong key gets ES104 "Invalid payload signature").
 */
const crypto = require('crypto');
const { env } = require('../../config/env');
const logger = require('../../config/logger');
const ApiError = require('../../utils/ApiError');

const SIGNED_FIELDS = 'total_amount,transaction_uuid,product_code';
const STATUS_TIMEOUT_MS = 10_000;

function config() {
  return env.ESEWA;
}

/** Whether payments run in eSewa's sandbox (ESEWA_ENV=test). */
function isTestMode() {
  return config().mode === 'test';
}

function sign(message, secret = config().secretKey) {
  return crypto.createHmac('sha256', secret).update(message).digest('base64');
}

function returnUrls() {
  const base = `${env.PUBLIC_BASE_URL}/api/v1/payments/esewa`;
  return { successUrl: `${base}/success`, failureUrl: `${base}/failure` };
}

/** Form fields for a payment of `amountNpr` (whole rupees) known as `uuid`. */
function checkout({ uuid, amountNpr }) {
  const { productCode, formUrl } = config();
  const { successUrl, failureUrl } = returnUrls();
  const total = String(amountNpr);
  const fields = {
    amount: total,
    tax_amount: '0',
    total_amount: total,
    transaction_uuid: uuid,
    product_code: productCode,
    product_service_charge: '0',
    product_delivery_charge: '0',
    success_url: successUrl,
    failure_url: failureUrl,
    signed_field_names: SIGNED_FIELDS,
  };
  fields.signature = sign(
    `total_amount=${total},transaction_uuid=${uuid},product_code=${productCode}`,
  );
  return { formUrl, successUrl, failureUrl, fields, testMode: isTestMode() };
}

/** The value of `field` exactly as written in the JSON text (eSewa signs "100.0", not 100). */
function rawValue(json, field) {
  const pattern = String.raw`"${field}"\s*:\s*("((?:[^"\\]|\\.)*)"|[^,}\s]+)`;
  const match = new RegExp(pattern).exec(json);
  if (!match) return undefined;
  return match[2] !== undefined ? match[2] : match[1];
}

function toRupees(value) {
  const n = Number(String(value).replace(/,/g, ''));
  return Number.isFinite(n) ? n : NaN;
}

/**
 * Decodes and checks the `data` eSewa adds to the success URL. Returns
 * { uuid, status, totalNpr, transactionCode } or throws 400 INVALID_PAYMENT_DATA.
 */
function readReturnData(data) {
  const invalid = () =>
    ApiError.badRequest('The payment confirmation is not valid', 'INVALID_PAYMENT_DATA');
  let text;
  let body;
  try {
    text = Buffer.from(String(data), 'base64').toString('utf8');
    body = JSON.parse(text);
  } catch {
    throw invalid();
  }
  const names = typeof body.signed_field_names === 'string' ? body.signed_field_names : '';
  if (!names || typeof body.signature !== 'string') throw invalid();
  const message = names
    .split(',')
    .map((name) => `${name}=${rawValue(text, name) ?? ''}`)
    .join(',');
  const expected = Buffer.from(sign(message));
  const given = Buffer.from(body.signature);
  if (expected.length !== given.length || !crypto.timingSafeEqual(expected, given)) {
    throw invalid();
  }
  if (body.product_code !== config().productCode) throw invalid();
  return {
    uuid: body.transaction_uuid,
    status: body.status,
    totalNpr: toRupees(rawValue(text, 'total_amount')),
    transactionCode: body.transaction_code ?? null,
  };
}

async function defaultFetcher(url) {
  const res = await fetch(url, { signal: AbortSignal.timeout(STATUS_TIMEOUT_MS) });
  if (!res.ok) throw new Error(`eSewa status API answered ${res.status}`);
  return res.json();
}

let fetcher = defaultFetcher;

/** Tests swap in a fake: (url) => status JSON. Null restores the real one. */
function setStatusFetcher(fake) {
  fetcher = fake ?? defaultFetcher;
}

/**
 * eSewa's own view of a payment: { status, totalNpr, refId }, or
 * { status: 'UNREACHABLE' } when eSewa can't be asked right now.
 * status: COMPLETE | PENDING | NOT_FOUND | CANCELED | FULL_REFUND | PARTIAL_REFUND | AMBIGUOUS
 */
async function checkStatus({ uuid, amountNpr }) {
  const { statusUrl, productCode } = config();
  const url = new URL(statusUrl);
  url.searchParams.set('product_code', productCode);
  url.searchParams.set('total_amount', String(amountNpr));
  url.searchParams.set('transaction_uuid', uuid);
  try {
    const body = await fetcher(url.toString());
    if (!body || typeof body.status !== 'string' || !body.status) {
      // e.g. { "code": 0, "error_message": "Service is currently unavailable" }:
      // eSewa's own timeout, so the payment's state is unknown, not ambiguous.
      throw new Error(`eSewa status API error: ${body?.error_message ?? 'no status'}`);
    }
    return {
      status: body.status,
      totalNpr: toRupees(body.total_amount),
      refId: body.ref_id ?? null,
    };
  } catch (err) {
    logger.warn({ err: { message: err.message } }, 'eSewa status check failed');
    return { status: 'UNREACHABLE', totalNpr: NaN, refId: null };
  }
}

module.exports = {
  SIGNED_FIELDS,
  isTestMode,
  sign,
  checkout,
  readReturnData,
  checkStatus,
  setStatusFetcher,
  returnUrls,
};
