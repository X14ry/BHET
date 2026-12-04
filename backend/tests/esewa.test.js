'use strict';

/**
 * eSewa ePay v2 details from https://developer.esewa.com.np/pages/Epay
 * (re-checked 2026-12-03).
 */
const crypto = require('crypto');
const { parseEnv } = require('../src/config/env');
const esewa = require('../src/modules/payments/esewa');

afterEach(() => esewa.setStatusFetcher(null));

const baseEnv = {
  NODE_ENV: 'development',
  DB_USER: 'bhet_app',
  DB_NAME: 'bhet',
  JWT_ACCESS_SECRET: 'a'.repeat(48),
  JWT_REFRESH_SECRET: 'b'.repeat(48),
  PUBLIC_BASE_URL: 'http://192.168.1.10:4000',
};

describe('eSewa config', () => {
  it('uses the documented UAT URLs and test merchant by default', () => {
    expect(parseEnv(baseEnv).ESEWA).toMatchObject({
      mode: 'test',
      productCode: 'EPAYTEST',
      secretKey: '8gBm/:&EnhH.1/q',
      formUrl: 'https://rc-epay.esewa.com.np/api/epay/main/v2/form',
      statusUrl: 'https://rc.esewa.com.np/api/epay/transaction/status/',
    });
  });

  it('uses the documented production URLs when live', () => {
    const live = parseEnv({
      ...baseEnv,
      ESEWA_ENV: 'live',
      ESEWA_PRODUCT_CODE: 'NP-ES-BHET',
      ESEWA_SECRET_KEY: 'live-secret',
    }).ESEWA;
    expect(live.formUrl).toBe('https://epay.esewa.com.np/api/epay/main/v2/form');
    expect(live.statusUrl).toBe('https://esewa.com.np/api/epay/transaction/status/');
  });
});

describe('readReturnData', () => {
  /** A success-URL `data` payload shaped like the docs' example. */
  function encode(fields) {
    const message = fields.signed_field_names
      .split(',')
      .map((name) => `${name}=${fields[name]}`)
      .join(',');
    const signature = esewa.sign(message);
    return Buffer.from(JSON.stringify({ ...fields, signature })).toString('base64');
  }

  it('verifies a payload whose total_amount has a thousands separator', () => {
    const data = encode({
      transaction_code: '0LD5CEH',
      status: 'COMPLETE',
      total_amount: '1,000.0',
      transaction_uuid: 'BHET-abc-1234',
      product_code: 'EPAYTEST',
      signed_field_names:
        'transaction_code,status,total_amount,transaction_uuid,product_code,signed_field_names',
    });
    expect(esewa.readReturnData(data)).toEqual({
      uuid: 'BHET-abc-1234',
      status: 'COMPLETE',
      totalNpr: 1000,
      transactionCode: '0LD5CEH',
    });
  });

  it('rejects a payload signed with another key', () => {
    const fields = {
      status: 'COMPLETE',
      total_amount: '100.0',
      transaction_uuid: 'x-1',
      product_code: 'EPAYTEST',
      signed_field_names: 'status,total_amount,transaction_uuid,product_code',
    };
    const message = 'status=COMPLETE,total_amount=100.0,transaction_uuid=x-1,product_code=EPAYTEST';
    const signature = crypto.createHmac('sha256', 'wrong').update(message).digest('base64');
    const data = Buffer.from(JSON.stringify({ ...fields, signature })).toString('base64');
    expect(() => esewa.readReturnData(data)).toThrow('The payment confirmation is not valid');
  });
});

describe('checkStatus', () => {
  it('reads a documented status response', async () => {
    let asked;
    esewa.setStatusFetcher(async (url) => {
      asked = new URL(url);
      return {
        product_code: 'EPAYTEST',
        transaction_uuid: 'x-1',
        total_amount: 100.0,
        status: 'COMPLETE',
        ref_id: '0007G36',
      };
    });
    await expect(esewa.checkStatus({ uuid: 'x-1', amountNpr: 100 })).resolves.toEqual({
      status: 'COMPLETE',
      totalNpr: 100,
      refId: '0007G36',
    });
    expect(Object.fromEntries(asked.searchParams)).toEqual({
      product_code: 'EPAYTEST',
      total_amount: '100',
      transaction_uuid: 'x-1',
    });
  });

  it('treats "Service is currently unavailable" as unreachable, not a status', async () => {
    esewa.setStatusFetcher(async () => ({
      code: 0,
      error_message: 'Service is currently unavailable',
    }));
    await expect(esewa.checkStatus({ uuid: 'x-1', amountNpr: 100 })).resolves.toMatchObject({
      status: 'UNREACHABLE',
    });
  });
});
