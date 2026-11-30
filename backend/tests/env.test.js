'use strict';

const { parseEnv, EnvValidationError } = require('../src/config/env');

const valid = {
  NODE_ENV: 'development',
  DB_USER: 'bhet_app',
  DB_NAME: 'bhet',
  JWT_ACCESS_SECRET: 'a'.repeat(48),
  JWT_REFRESH_SECRET: 'b'.repeat(48),
  PUBLIC_BASE_URL: 'http://192.168.1.10:4000/',
};

describe('parseEnv', () => {
  it('applies defaults and derived values', () => {
    const env = parseEnv(valid);
    expect(env.PORT).toBe(4000);
    expect(env.ACCESS_TTL).toBe('15m');
    expect(env.REFRESH_TTL_DAYS).toBe(30);
    expect(env.BCRYPT_COST).toBe(12);
    expect(env.FCM_ENABLED).toBe(false);
    expect(env.STORAGE_DRIVER).toBe('local');
    expect(env.CORS_ORIGINS).toBe('*');
    expect(env.PUBLIC_BASE_URL).toBe('http://192.168.1.10:4000');
  });

  it('treats empty strings as unset', () => {
    const env = parseEnv({ ...valid, PORT: '', FIREBASE_SERVICE_ACCOUNT_PATH: '' });
    expect(env.PORT).toBe(4000);
    expect(env.FIREBASE_SERVICE_ACCOUNT_PATH).toBeUndefined();
  });

  it('splits a comma-separated CORS origin list', () => {
    const env = parseEnv({ ...valid, CORS_ORIGIN: 'http://a.test, http://b.test' });
    expect(env.CORS_ORIGINS).toEqual(['http://a.test', 'http://b.test']);
  });

  it('defaults APP_TIMEZONE to Nepal time and rejects unknown zones', () => {
    expect(parseEnv(valid).APP_TIMEZONE).toBe('Asia/Kathmandu');
    expect(parseEnv({ ...valid, APP_TIMEZONE: 'Europe/London' }).APP_TIMEZONE).toBe(
      'Europe/London',
    );
    expect(() => parseEnv({ ...valid, APP_TIMEZONE: 'Mars/Olympus' })).toThrow(/APP_TIMEZONE/);
  });

  it('fails fast with a readable message when secrets are missing', () => {
    const { JWT_ACCESS_SECRET: _omit, ...rest } = valid;
    expect(() => parseEnv(rest)).toThrow(EnvValidationError);
    expect(() => parseEnv(rest)).toThrow(/JWT_ACCESS_SECRET/);
  });

  it('rejects short or identical JWT secrets', () => {
    expect(() => parseEnv({ ...valid, JWT_ACCESS_SECRET: 'short' })).toThrow(/at least 32/);
    expect(() => parseEnv({ ...valid, JWT_REFRESH_SECRET: valid.JWT_ACCESS_SECRET })).toThrow(
      /different/,
    );
  });

  it('rejects unsafe database names', () => {
    expect(() => parseEnv({ ...valid, DB_NAME: 'bhet; DROP' })).toThrow(/DB_NAME/);
  });

  it('requires a *_test database when NODE_ENV=test', () => {
    expect(() => parseEnv({ ...valid, NODE_ENV: 'test' })).toThrow(/_test/);
    expect(parseEnv({ ...valid, NODE_ENV: 'test', DB_NAME: 'bhet_test' }).DB_NAME).toBe(
      'bhet_test',
    );
  });

  it('requires a service account when Firebase features are enabled', () => {
    expect(() => parseEnv({ ...valid, FCM_ENABLED: 'true' })).toThrow(
      /FIREBASE_SERVICE_ACCOUNT_PATH/,
    );
    expect(() => parseEnv({ ...valid, FCM_ENABLED: 'yes' })).toThrow(/FCM_ENABLED/);
  });

  it('refuses a wildcard CORS origin in production', () => {
    expect(() => parseEnv({ ...valid, NODE_ENV: 'production' })).toThrow(/CORS_ORIGIN/);
  });
});
