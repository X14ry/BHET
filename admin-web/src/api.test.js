import { beforeEach, describe, expect, it, vi } from 'vitest';

const STORE = 'bhet.admin.session';

/** A fetch Response-like object. */
function reply(status, json) {
  return Promise.resolve({
    status,
    ok: status >= 200 && status < 300,
    json: () => Promise.resolve(json),
  });
}

/** api.js reads the stored session when it loads, so each test imports a fresh copy. */
async function loadApi({ session } = {}) {
  vi.resetModules();
  if (session) sessionStorage.setItem(STORE, JSON.stringify(session));
  return import('./api.js');
}

beforeEach(() => {
  globalThis.fetch = vi.fn();
});

describe('signIn', () => {
  it('keeps a moderator session in sessionStorage', async () => {
    const { signIn, currentSession } = await loadApi();
    fetch.mockReturnValueOnce(
      reply(200, {
        data: {
          accessToken: 'a1',
          refreshToken: 'r1',
          user: { role: 'ADMIN', email: 'mod@bhet.local' },
        },
      }),
    );
    await signIn('mod@bhet.local', 'pw');
    expect(currentSession()).toEqual({ accessToken: 'a1', refreshToken: 'r1', email: 'mod@bhet.local' });
    expect(JSON.parse(sessionStorage.getItem(STORE)).accessToken).toBe('a1');
    const [url, init] = fetch.mock.calls[0];
    expect(url).toBe('/api/v1/auth/login');
    expect(JSON.parse(init.body)).toEqual({ email: 'mod@bhet.local', password: 'pw' });
  });

  it('refuses a non-moderator and logs that session out again', async () => {
    const { signIn, currentSession } = await loadApi();
    fetch
      .mockReturnValueOnce(
        reply(200, { data: { accessToken: 'a', refreshToken: 'r', user: { role: 'USER' } } }),
      )
      .mockReturnValueOnce(reply(204));
    await expect(signIn('user@x.test', 'pw')).rejects.toMatchObject({ status: 403, code: 'ADMIN_ONLY' });
    expect(currentSession()).toBeNull();
    expect(fetch.mock.calls[1][0]).toBe('/api/v1/auth/logout');
    expect(JSON.parse(fetch.mock.calls[1][1].body)).toEqual({ refreshToken: 'r' });
  });

  it("turns the API's error envelope into an ApiError", async () => {
    const { signIn, ApiError } = await loadApi();
    fetch.mockReturnValueOnce(
      reply(422, {
        error: {
          code: 'VALIDATION_ERROR',
          message: 'Check the form',
          details: [{ path: 'email', message: 'Invalid email' }],
        },
      }),
    );
    const err = await signIn('bad', 'pw').catch((e) => e);
    expect(err).toBeInstanceOf(ApiError);
    expect(err).toMatchObject({ status: 422, code: 'VALIDATION_ERROR', message: 'Check the form' });
    expect(err.details).toEqual([{ path: 'email', message: 'Invalid email' }]);
  });

  it('reports a network failure plainly', async () => {
    const { signIn } = await loadApi();
    fetch.mockRejectedValueOnce(new TypeError('Failed to fetch'));
    await expect(signIn('a@b.c', 'pw')).rejects.toMatchObject({ status: 0, code: 'NETWORK' });
  });
});

describe('api', () => {
  const session = { accessToken: 'old', refreshToken: 'r1', email: 'mod@bhet.local' };

  it('sends the access token', async () => {
    const { api } = await loadApi({ session });
    fetch.mockReturnValueOnce(reply(200, { data: { ok: true } }));
    expect(await api('GET', '/admin/summary')).toEqual({ data: { ok: true } });
    expect(fetch.mock.calls[0][1].headers.Authorization).toBe('Bearer old');
  });

  it('refreshes once on 401 and retries with the new token', async () => {
    const { api, currentSession } = await loadApi({ session });
    fetch
      .mockReturnValueOnce(reply(401, { error: { code: 'TOKEN_EXPIRED' } }))
      .mockReturnValueOnce(reply(200, { data: { accessToken: 'new', refreshToken: 'r2' } }))
      .mockReturnValueOnce(reply(200, { data: [1, 2] }));
    expect(await api('GET', '/admin/users')).toEqual({ data: [1, 2] });
    expect(fetch.mock.calls[1][0]).toBe('/api/v1/auth/refresh');
    expect(fetch.mock.calls[2][1].headers.Authorization).toBe('Bearer new');
    expect(currentSession()).toMatchObject({ accessToken: 'new', refreshToken: 'r2', email: 'mod@bhet.local' });
  });

  it('shares one refresh between parallel calls (a reused refresh token would end every session)', async () => {
    const { api } = await loadApi({ session });
    fetch.mockImplementation((url, init) => {
      if (url.endsWith('/auth/refresh')) return reply(200, { data: { accessToken: 'new', refreshToken: 'r2' } });
      return init.headers.Authorization === 'Bearer new'
        ? reply(200, { data: 'ok' })
        : reply(401, { error: { code: 'TOKEN_EXPIRED' } });
    });
    await Promise.all([api('GET', '/a'), api('GET', '/b'), api('GET', '/c')]);
    const refreshes = fetch.mock.calls.filter(([url]) => url.endsWith('/auth/refresh'));
    expect(refreshes).toHaveLength(1);
  });

  it('signs out and tells the app when the refresh token is refused', async () => {
    const { api, currentSession, setSignedOutHandler } = await loadApi({ session });
    const onSignedOut = vi.fn();
    setSignedOutHandler(onSignedOut);
    fetch
      .mockReturnValueOnce(reply(401, { error: { code: 'TOKEN_EXPIRED' } }))
      .mockReturnValueOnce(reply(401, { error: { code: 'INVALID_REFRESH_TOKEN' } }));
    await expect(api('GET', '/admin/users')).rejects.toMatchObject({ code: 'SIGNED_OUT' });
    expect(currentSession()).toBeNull();
    expect(sessionStorage.getItem(STORE)).toBeNull();
    expect(onSignedOut).toHaveBeenCalledWith('Your session ended. Please sign in again.');
  });

  it('does not refresh on other errors', async () => {
    const { api } = await loadApi({ session });
    fetch.mockReturnValueOnce(reply(403, { error: { code: 'ADMIN_ONLY', message: 'Moderator access only' } }));
    await expect(api('GET', '/admin/users')).rejects.toMatchObject({ status: 403, code: 'ADMIN_ONLY' });
    expect(fetch).toHaveBeenCalledTimes(1);
  });

  it('without a session, asks to sign in without calling the server', async () => {
    const { api } = await loadApi();
    await expect(api('GET', '/admin/users')).rejects.toMatchObject({ code: 'SIGNED_OUT' });
    expect(fetch).not.toHaveBeenCalled();
  });
});

describe('signOut', () => {
  it('forgets the session and revokes the refresh token', async () => {
    const { signOut, currentSession } = await loadApi({
      session: { accessToken: 'a', refreshToken: 'r9', email: 'm@x' },
    });
    fetch.mockReturnValueOnce(reply(204));
    await signOut();
    expect(currentSession()).toBeNull();
    expect(JSON.parse(fetch.mock.calls[0][1].body)).toEqual({ refreshToken: 'r9' });
  });
});
