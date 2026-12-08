/*
 * Talks to the BHET API (same origin: the API server also serves this panel).
 * Signs in with POST /auth/login and uses the moderator routes under
 * /api/v1/admin. Tokens live in sessionStorage, so closing the tab signs out.
 */
const API = '/api/v1';
const STORE = 'bhet.admin.session';

export class ApiError extends Error {
  constructor(status, code, message, details) {
    super(message);
    this.status = status;
    this.code = code;
    // For 422 VALIDATION_ERROR: [{ path: "schedules.0.startTime", message }]
    this.details = details || [];
  }
}

function readSession() {
  try {
    return JSON.parse(sessionStorage.getItem(STORE));
  } catch {
    return null;
  }
}

let session = readSession();
let onSignedOut = () => {};

function saveSession(next) {
  session = next;
  try {
    if (next) sessionStorage.setItem(STORE, JSON.stringify(next));
    else sessionStorage.removeItem(STORE);
  } catch {
    // Private mode: the session lasts until the page is reloaded.
  }
}

export const currentSession = () => session;

/** Called when the session ends by itself (the refresh token stopped working). */
export function setSignedOutHandler(handler) {
  onSignedOut = handler;
}

async function rawCall(method, path, body, token) {
  const headers = { Accept: 'application/json' };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (token) headers.Authorization = `Bearer ${token}`;
  let res;
  try {
    res = await fetch(API + path, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  } catch {
    throw new ApiError(0, 'NETWORK', "Can't reach the BHET server.");
  }
  if (res.status === 204) return null;
  const json = await res.json().catch(() => ({}));
  if (!res.ok) {
    const err = json.error || {};
    throw new ApiError(
      res.status,
      err.code,
      err.message || `Request failed (${res.status})`,
      err.details,
    );
  }
  return json;
}

let refreshing = null;
function refreshTokens() {
  if (!refreshing) {
    refreshing = rawCall('POST', '/auth/refresh', { refreshToken: session.refreshToken })
      .then((json) => saveSession({ ...session, ...json.data }))
      .finally(() => {
        refreshing = null;
      });
  }
  return refreshing;
}

/** An authenticated call; refreshes the access token once when it has expired. */
export async function api(method, path, body) {
  if (!session) throw new ApiError(401, 'SIGNED_OUT', 'Please sign in again.');
  try {
    return await rawCall(method, path, body, session.accessToken);
  } catch (err) {
    if (err.status !== 401) throw err;
    try {
      await refreshTokens();
    } catch {
      saveSession(null);
      onSignedOut('Your session ended. Please sign in again.');
      throw new ApiError(401, 'SIGNED_OUT', 'Please sign in again.');
    }
    return rawCall(method, path, body, session.accessToken);
  }
}

/** Signs in; only moderator (ADMIN) accounts are kept. */
export async function signIn(email, password) {
  const { data } = await rawCall('POST', '/auth/login', { email, password });
  if (data.user.role !== 'ADMIN') {
    // Don't leave a session behind that the panel can't use.
    rawCall('POST', '/auth/logout', { refreshToken: data.refreshToken }).catch(() => {});
    throw new ApiError(403, 'ADMIN_ONLY', 'This account is not a moderator.');
  }
  saveSession({
    accessToken: data.accessToken,
    refreshToken: data.refreshToken,
    email: data.user.email,
  });
  return session;
}

export async function signOut() {
  const token = session?.refreshToken;
  saveSession(null);
  if (token) await rawCall('POST', '/auth/logout', { refreshToken: token }).catch(() => {});
}
