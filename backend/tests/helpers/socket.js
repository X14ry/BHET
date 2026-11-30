'use strict';

/**
 * Real Socket.IO server (on a random port) plus socket.io-client helpers.
 * The server uses the same Express app, so REST calls through supertest also
 * push events to the connected test clients.
 */
const http = require('http');
const { io: ioClient } = require('socket.io-client');
const app = require('../../src/app');
const { createSocketServer } = require('../../src/sockets');
const hub = require('../../src/sockets/hub');

async function startRealtimeServer() {
  const server = http.createServer(app);
  const io = createSocketServer(server);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const url = `http://127.0.0.1:${server.address().port}`;
  const clients = new Set();

  function open(token) {
    const socket = ioClient(url, {
      auth: token === undefined ? {} : { token },
      transports: ['websocket'],
      reconnection: false,
      forceNew: true,
    });
    clients.add(socket);
    return socket;
  }

  /** Resolves with a connected socket; rejects with the connect_error. */
  function connect(token) {
    const socket = open(token);
    return new Promise((resolve, reject) => {
      socket.once('connect', () => resolve(socket));
      socket.once('connect_error', reject);
    });
  }

  /** Resolves with the connect_error (fails the test if the handshake succeeds). */
  function connectError(token) {
    const socket = open(token);
    return new Promise((resolve, reject) => {
      socket.once('connect', () => reject(new Error('handshake unexpectedly succeeded')));
      socket.once('connect_error', resolve);
    });
  }

  function disconnectAll() {
    for (const socket of clients) socket.disconnect();
    clients.clear();
  }

  async function close() {
    disconnectAll();
    hub.detach();
    await new Promise((resolve) => io.close(resolve));
  }

  return { url, connect, connectError, disconnectAll, close };
}

/** Emits with an acknowledgement (fails after 3 s). */
function ack(socket, event, payload) {
  const timed = socket.timeout(3000);
  return payload === undefined ? timed.emitWithAck(event) : timed.emitWithAck(event, payload);
}

/** Next `event` on `socket` that passes `filter`. */
function nextEvent(socket, event, { timeout = 2000, filter = () => true } = {}) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      socket.off(event, listener);
      reject(new Error(`timed out waiting for ${event}`));
    }, timeout);
    function listener(payload) {
      if (!filter(payload)) return;
      clearTimeout(timer);
      socket.off(event, listener);
      resolve(payload);
    }
    socket.on(event, listener);
  });
}

/** Collects every `event` received during `ms` milliseconds. */
function collect(socket, event, ms = 300) {
  const received = [];
  const listener = (payload) => received.push(payload);
  socket.on(event, listener);
  return new Promise((resolve) => {
    setTimeout(() => {
      socket.off(event, listener);
      resolve(received);
    }, ms);
  });
}

module.exports = { startRealtimeServer, ack, nextEvent, collect };
