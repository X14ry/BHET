'use strict';

/**
 * Loads and validates environment configuration at startup (fail fast).
 *
 * Load order: in tests `.env.test` is read first, then `.env`. dotenv never
 * overrides a variable that is already set, so the first file (or the real
 * process environment) wins.
 */
const path = require('path');
const dotenv = require('dotenv');
const { z } = require('zod');

const BACKEND_ROOT = path.resolve(__dirname, '..', '..');

if (process.env.NODE_ENV === 'test') {
  dotenv.config({ path: path.join(BACKEND_ROOT, '.env.test') });
}
dotenv.config({ path: path.join(BACKEND_ROOT, '.env') });

class EnvValidationError extends Error {
  constructor(message) {
    super(message);
    this.name = 'EnvValidationError';
  }
}

const booleanString = z
  .enum(['true', 'false'], { error: 'must be "true" or "false"' })
  .default('false')
  .transform((value) => value === 'true');

const port = z.coerce.number().int().min(1).max(65535);

/** eSewa's sandbox: public test merchant, checked against eSewa on 2026-12-01. */
const ESEWA_TEST = Object.freeze({
  productCode: 'EPAYTEST',
  secretKey: '8gBm/:&EnhH.1/q',
  formUrl: 'https://rc-epay.esewa.com.np/api/epay/main/v2/form',
  statusUrl: 'https://rc.esewa.com.np/api/epay/transaction/status/',
});
const ESEWA_LIVE_URLS = Object.freeze({
  formUrl: 'https://epay.esewa.com.np/api/epay/main/v2/form',
  // Production status host is esewa.com.np, not epay. (developer.esewa.com.np/pages/Epay, 2026-12-03)
  statusUrl: 'https://esewa.com.np/api/epay/transaction/status/',
});

function esewaConfig(cfg) {
  const defaults = cfg.ESEWA_ENV === 'live' ? { ...ESEWA_LIVE_URLS } : ESEWA_TEST;
  return Object.freeze({
    mode: cfg.ESEWA_ENV,
    productCode: cfg.ESEWA_PRODUCT_CODE ?? defaults.productCode,
    secretKey: cfg.ESEWA_SECRET_KEY ?? defaults.secretKey,
    formUrl: cfg.ESEWA_FORM_URL ?? defaults.formUrl,
    statusUrl: cfg.ESEWA_STATUS_URL ?? defaults.statusUrl,
  });
}

function isValidTimeZone(timeZone) {
  try {
    new Intl.DateTimeFormat('en', { timeZone });
    return true;
  } catch {
    return false;
  }
}

const envSchema = z
  .object({
    NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
    HOST: z.string().min(1).default('0.0.0.0'),
    PORT: port.default(4000),
    LOG_LEVEL: z
      .enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'])
      .default('info'),
    TRUST_PROXY: z.coerce.number().int().min(0).max(10).default(0),

    DB_HOST: z.string().min(1).default('127.0.0.1'),
    DB_PORT: port.default(3306),
    DB_USER: z.string({ error: 'is required' }).min(1),
    DB_PASSWORD: z.string().default(''),
    DB_NAME: z
      .string({ error: 'is required' })
      .regex(/^[A-Za-z0-9_]{1,64}$/, { error: 'may only contain letters, digits and underscores' }),
    DB_CONNECTION_LIMIT: z.coerce.number().int().min(1).max(100).default(10),

    JWT_ACCESS_SECRET: z
      .string({ error: 'is required (run `npm run setup:env` to generate one)' })
      .min(32, { error: 'must be at least 32 characters' }),
    JWT_REFRESH_SECRET: z
      .string({ error: 'is required (run `npm run setup:env` to generate one)' })
      .min(32, { error: 'must be at least 32 characters' }),
    ACCESS_TTL: z
      .string()
      .regex(/^\d+[smhd]$/, { error: 'must be a duration such as 15m or 1h' })
      .default('15m'),
    REFRESH_TTL_DAYS: z.coerce.number().int().min(1).max(365).default(30),
    BCRYPT_COST: z.coerce.number().int().min(10).max(15).default(12),

    CORS_ORIGIN: z.string().min(1).default('*'),

    // Time zone for human-readable times (meetup share text). IANA name.
    APP_TIMEZONE: z
      .string()
      .refine(isValidTimeZone, { error: 'must be an IANA time zone such as Asia/Kathmandu' })
      .default('Asia/Kathmandu'),

    UPLOAD_DIR: z.string().min(1).default('uploads'),
    PUBLIC_BASE_URL: z.url({ error: 'must be a full URL such as http://192.168.1.10:4000' }),
    STORAGE_DRIVER: z.enum(['local', 'firebase']).default('local'),

    FCM_ENABLED: booleanString,
    FIREBASE_SERVICE_ACCOUNT_PATH: z.string().optional(),
    FIREBASE_STORAGE_BUCKET: z.string().optional(),

    // eSewa ePay v2. "test" uses eSewa's sandbox (no real money) with its
    // public test merchant; "live" needs your own product code and key.
    ESEWA_ENV: z.enum(['test', 'live']).default('test'),
    ESEWA_PRODUCT_CODE: z.string().min(1).optional(),
    ESEWA_SECRET_KEY: z.string().min(1).optional(),
    ESEWA_FORM_URL: z.url().optional(),
    ESEWA_STATUS_URL: z.url().optional(),
  })
  .superRefine((cfg, ctx) => {
    if (cfg.JWT_ACCESS_SECRET === cfg.JWT_REFRESH_SECRET) {
      ctx.addIssue({
        code: 'custom',
        path: ['JWT_REFRESH_SECRET'],
        message: 'must be different from JWT_ACCESS_SECRET',
      });
    }
    if (cfg.ESEWA_ENV === 'live') {
      for (const key of ['ESEWA_PRODUCT_CODE', 'ESEWA_SECRET_KEY']) {
        if (!cfg[key]) {
          ctx.addIssue({ code: 'custom', path: [key], message: 'is required when ESEWA_ENV=live' });
        }
      }
      if (cfg.ESEWA_PRODUCT_CODE === ESEWA_TEST.productCode) {
        ctx.addIssue({
          code: 'custom',
          path: ['ESEWA_PRODUCT_CODE'],
          message: 'EPAYTEST is the sandbox merchant; use your own code with ESEWA_ENV=live',
        });
      }
    }
    if (cfg.NODE_ENV === 'test' && !cfg.DB_NAME.endsWith('_test')) {
      ctx.addIssue({
        code: 'custom',
        path: ['DB_NAME'],
        message: 'must end with "_test" when NODE_ENV=test (tests recreate this database)',
      });
    }
    const needsServiceAccount = cfg.FCM_ENABLED || cfg.STORAGE_DRIVER === 'firebase';
    if (needsServiceAccount && !cfg.FIREBASE_SERVICE_ACCOUNT_PATH) {
      ctx.addIssue({
        code: 'custom',
        path: ['FIREBASE_SERVICE_ACCOUNT_PATH'],
        message: 'is required when FCM_ENABLED=true or STORAGE_DRIVER=firebase',
      });
    }
    if (cfg.STORAGE_DRIVER === 'firebase' && !cfg.FIREBASE_STORAGE_BUCKET) {
      ctx.addIssue({
        code: 'custom',
        path: ['FIREBASE_STORAGE_BUCKET'],
        message: 'is required when STORAGE_DRIVER=firebase',
      });
    }
    if (cfg.NODE_ENV === 'production' && cfg.CORS_ORIGIN === '*') {
      ctx.addIssue({
        code: 'custom',
        path: ['CORS_ORIGIN'],
        message: 'must list explicit origins in production',
      });
    }
  })
  .transform((cfg) => ({
    ...cfg,
    CORS_ORIGINS:
      cfg.CORS_ORIGIN === '*'
        ? '*'
        : cfg.CORS_ORIGIN.split(',')
            .map((origin) => origin.trim())
            .filter(Boolean),
    UPLOAD_DIR_ABS: path.resolve(BACKEND_ROOT, cfg.UPLOAD_DIR),
    PUBLIC_BASE_URL: cfg.PUBLIC_BASE_URL.replace(/\/+$/, ''),
    ESEWA: esewaConfig(cfg),
  }));

/**
 * Validates a raw environment object. Empty strings are treated as "not set"
 * so that defaults apply to lines like `PORT=` in a .env file.
 */
function parseEnv(raw) {
  const cleaned = Object.fromEntries(
    Object.entries(raw).filter(([, value]) => value !== undefined && value !== ''),
  );
  const result = envSchema.safeParse(cleaned);
  if (!result.success) {
    const lines = result.error.issues.map(
      (issue) => `  - ${issue.path.join('.') || '(root)'}: ${issue.message}`,
    );
    throw new EnvValidationError(
      [
        'Invalid environment configuration:',
        ...lines,
        'Fix backend/.env (see backend/.env.example), or run `npm run setup:env` to create one.',
      ].join('\n'),
    );
  }
  return Object.freeze(result.data);
}

let env;
try {
  env = parseEnv(process.env);
} catch (err) {
  if (err instanceof EnvValidationError && process.env.NODE_ENV !== 'test') {
    console.error(err.message);
    process.exit(1);
  }
  throw err;
}

module.exports = { env, parseEnv, EnvValidationError, BACKEND_ROOT };
