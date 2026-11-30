'use strict';

/**
 * Integration smoke test against a RUNNING backend (master prompt, section 9):
 *
 *   register 2 users -> complete profiles -> mutual like -> chat message over
 *   the socket -> propose + accept a meetup -> block -> confirm hidden from
 *   discovery (both ways)
 *
 * Usage (the server must run with NODE_ENV=development, which returns the
 * simulated email codes as `devOtp`):
 *
 *   npm run dev                      # in one terminal
 *   npm run smoke                    # in another
 *   npm run smoke -- --base-url=http://192.168.1.10:4000
 *
 * The two accounts are deleted at the end (also after a failure), so the
 * script can be repeated. Reports/audit rows stay anonymised, as designed.
 * Exit code 0 = every step passed. See tests/smoke.md.
 */
const crypto = require('crypto');
const { io } = require('socket.io-client');

const arg = process.argv.find((a) => a.startsWith('--base-url='));
const BASE = (
  arg ? arg.slice('--base-url='.length) : process.env.SMOKE_BASE_URL || 'http://localhost:4000'
).replace(/\/+$/, '');
const API = `${BASE}/api/v1`;
const PASSWORD = 'SmokeTest2026';

let step = 0;
function ok(message) {
  step += 1;
  console.log(`  ok ${step}  ${message}`);
}

function check(condition, message) {
  if (!condition) throw new Error(`Check failed: ${message}`);
}

async function call(method, path, { token, body } = {}) {
  const response = await fetch(`${API}${path}`, {
    method,
    headers: {
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = text;
  }
  if (!response.ok) {
    const error = json && json.error ? `${json.error.code}: ${json.error.message}` : text;
    throw new Error(`${method} ${path} -> ${response.status} ${error}`);
  }
  return json && typeof json === 'object' && 'data' in json ? json.data : json;
}

async function registerAndLogin(label) {
  const email = `smoke-${Date.now()}-${crypto.randomBytes(3).toString('hex')}-${label}@smoke.bhet.test`;
  const registered = await call('POST', '/auth/register', {
    body: { email, password: PASSWORD, dateOfBirth: '1998-04-12' },
  });
  check(
    typeof registered.devOtp === 'string',
    'no devOtp in the register response: start the server with NODE_ENV=development',
  );
  await call('POST', '/auth/verify-email', { body: { email, otp: registered.devOtp } });
  const session = await call('POST', '/auth/login', { body: { email, password: PASSWORD } });
  return { email, token: session.accessToken, id: session.user.id, label };
}

async function completeProfile(user, catalog, name) {
  await call('PUT', '/me/profile', {
    token: user.token,
    body: {
      displayName: name,
      gender: catalog.gender,
      intention: 'FRIENDS',
      areaId: catalog.areaId,
    },
  });
  const me = await call('PUT', '/me/interests', {
    token: user.token,
    body: { interestIds: catalog.interestIds },
  });
  check(me.profileComplete === true, `${name}'s profile is complete (missing: ${me.missing})`);
}

/** Every card id the user can see, across all pages. */
async function discoverableIds(user) {
  const ids = new Set();
  let cursor = null;
  for (let page = 0; page < 50; page += 1) {
    const query = `/discovery?limit=20${cursor ? `&cursor=${encodeURIComponent(cursor)}` : ''}`;
    const response = await fetch(`${API}${query}`, {
      headers: { Authorization: `Bearer ${user.token}` },
    });
    const json = await response.json();
    if (!response.ok)
      throw new Error(`GET /discovery -> ${response.status} ${JSON.stringify(json.error)}`);
    for (const card of json.data) ids.add(card.userId);
    cursor = json.meta && json.meta.nextCursor;
    if (!cursor) break;
  }
  return ids;
}

function connectSocket(token) {
  const socket = io(BASE, {
    auth: { token },
    transports: ['websocket'],
    reconnection: false,
    forceNew: true,
  });
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('socket connect timed out')), 10000);
    socket.once('connect', () => {
      clearTimeout(timer);
      resolve(socket);
    });
    socket.once('connect_error', (error) => {
      clearTimeout(timer);
      reject(new Error(`socket rejected: ${error.data ? error.data.code : error.message}`));
    });
  });
}

function nextEvent(socket, event, predicate = () => true, ms = 10000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      socket.off(event, handler);
      reject(new Error(`no "${event}" event within ${ms} ms`));
    }, ms);
    function handler(payload) {
      if (!predicate(payload)) return;
      clearTimeout(timer);
      socket.off(event, handler);
      resolve(payload);
    }
    socket.on(event, handler);
  });
}

function emitWithAck(socket, event, payload) {
  return new Promise((resolve, reject) => {
    socket.timeout(10000).emit(event, payload, (error, ack) => {
      if (error) return reject(new Error(`no ack for ${event}`));
      if (!ack || !ack.ok)
        return reject(new Error(`${event} refused: ${JSON.stringify(ack && ack.error)}`));
      return resolve(ack);
    });
  });
}

async function main() {
  console.log(`BHET smoke test against ${API}`);
  const users = [];
  const sockets = [];
  try {
    const health = await call('GET', '/health');
    check(
      health.status === 'ok' && health.db === 'up',
      `health is ok (got ${JSON.stringify(health)})`,
    );
    ok('GET /health: ok, database up');

    const [areas, interests, genders] = await Promise.all([
      call('GET', '/meta/areas'),
      call('GET', '/meta/interests'),
      call('GET', '/meta/genders'),
    ]);
    const catalog = {
      areaId: areas[0].id,
      interestIds: interests.slice(0, 3).map((i) => i.id),
      gender: genders.find((g) => g.code === 'PREFER_NOT_TO_SAY')?.code || genders[0].code,
    };

    const asha = await registerAndLogin('a');
    users.push(asha);
    const bikash = await registerAndLogin('b');
    users.push(bikash);
    ok(`registered, verified and logged in 2 users (ids ${asha.id}, ${bikash.id})`);

    await completeProfile(asha, catalog, 'Smoke Asha');
    await completeProfile(bikash, catalog, 'Smoke Bikash');
    ok('both profiles complete (name, gender, Friends, area, 3 interests)');

    const ashaSees = await discoverableIds(asha);
    check(ashaSees.has(bikash.id), 'Asha finds Bikash in discovery');
    ok('Asha finds Bikash in discovery');

    const first = await call('POST', '/interactions', {
      token: asha.token,
      body: { toUserId: bikash.id, type: 'LIKE' },
    });
    check(first.matched === false, 'the first like is not a match yet');
    const ashaSocket = await connectSocket(asha.token);
    sockets.push(ashaSocket);
    const bikashSocket = await connectSocket(bikash.token);
    sockets.push(bikashSocket);
    const announced = nextEvent(ashaSocket, 'connection:new');
    const second = await call('POST', '/interactions', {
      token: bikash.token,
      body: { toUserId: asha.id, type: 'LIKE' },
    });
    check(second.matched === true && second.connection, 'the like back is a match');
    const connectionId = second.connection.id;
    const live = await announced;
    check(live.id === connectionId, 'connection:new reached Asha over the socket');
    ok(`mutual like -> connection ${connectionId} (announced live over Socket.IO)`);

    const clientId = crypto.randomUUID();
    const received = nextEvent(bikashSocket, 'chat:message', (m) => m.clientId === clientId);
    const ack = await emitWithAck(ashaSocket, 'chat:send', {
      connectionId,
      body: 'Namaste! Smoke test.',
      clientId,
    });
    check(
      ack.message && ack.message.body === 'Namaste! Smoke test.',
      'the send ack carries the stored message',
    );
    const message = await received;
    check(message.senderId === asha.id, 'Bikash received the message live');
    const history = await call('GET', `/connections/${connectionId}/messages`, {
      token: bikash.token,
    });
    check(
      history.some((m) => m.id === message.id),
      'the message is stored in the history',
    );
    ok('chat message sent over the socket, received live and stored');

    const venues = await call('GET', '/venues', { token: asha.token });
    check(venues.length > 0, 'public venues are seeded');
    const scheduledAt = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
    const plan = await call('POST', `/connections/${connectionId}/meetups`, {
      token: asha.token,
      body: { venueId: venues[0].id, scheduledAt, note: 'Smoke test plan' },
    });
    check(plan.status === 'PROPOSED', 'the plan starts as PROPOSED');
    const updated = nextEvent(
      ashaSocket,
      'meetup:updated',
      (p) => p.id === plan.id && p.status === 'ACCEPTED',
    );
    const accepted = await call('PATCH', `/meetups/${plan.id}`, {
      token: bikash.token,
      body: { action: 'ACCEPT' },
    });
    check(accepted.status === 'ACCEPTED', 'Bikash accepted');
    await updated;
    const share = await call('GET', `/meetups/${plan.id}/share-text`, { token: asha.token });
    check(
      typeof share === 'string' && share.includes(venues[0].name),
      'share text names the venue',
    );
    ok(`meetup at "${venues[0].name}" proposed, accepted (live update) and shareable`);

    const removed = nextEvent(
      bikashSocket,
      'connection:removed',
      (e) => e.connectionId === connectionId,
    );
    const blocked = await call('POST', '/safety/block', {
      token: asha.token,
      body: { userId: bikash.id },
    });
    check(blocked.blocked === true, 'block confirmed');
    const removal = await removed;
    check(removal.reason === 'UNMATCHED', 'the blocked person sees an unmatch, not a block');
    ok('Asha blocked Bikash; his chat ended live (reason UNMATCHED, the block is not revealed)');

    const [ashaAfter, bikashAfter] = await Promise.all([
      discoverableIds(asha),
      discoverableIds(bikash),
    ]);
    check(!ashaAfter.has(bikash.id), 'Bikash is hidden from Asha');
    check(!bikashAfter.has(asha.id), 'Asha is hidden from Bikash');
    const connections = await call('GET', '/connections', { token: bikash.token });
    check(
      !connections.some((c) => c.id === connectionId),
      "the connection is gone from Bikash's list",
    );
    let chatRefused = false;
    try {
      await call('POST', `/connections/${connectionId}/messages`, {
        token: bikash.token,
        body: { body: 'Still there?', clientId: crypto.randomUUID() },
      });
    } catch {
      chatRefused = true;
    }
    check(chatRefused, 'Bikash can no longer message Asha');
    ok('after the block: hidden from discovery both ways, connection and chat closed');

    console.log(`\nSMOKE TEST PASSED (${step} steps)`);
  } finally {
    for (const socket of sockets) socket.disconnect();
    for (const user of users) {
      try {
        await call('DELETE', '/me', { token: user.token, body: { password: PASSWORD } });
      } catch (error) {
        console.error(`  (cleanup) could not delete ${user.email}: ${error.message}`);
      }
    }
  }
}

main().catch((error) => {
  console.error(`\nSMOKE TEST FAILED at step ${step + 1}: ${error.message}`);
  process.exitCode = 1;
});
