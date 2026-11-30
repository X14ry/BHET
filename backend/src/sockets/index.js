'use strict';

/**
 * Socket.IO server. Clients connect with `io(url, { auth: { token: accessToken } })`.
 * The handshake is rejected unless the access token is valid and the account
 * is ACTIVE; the error reaches the client as `connect_error` with
 * `err.data.code` (UNAUTHORIZED, INVALID_TOKEN, TOKEN_EXPIRED, ACCOUNT_SUSPENDED).
 * On TOKEN_EXPIRED the app refreshes its token and reconnects.
 */
const { Server } = require('socket.io');
const { env } = require('../config/env');
const logger = require('../config/logger');
const ApiError = require('../utils/ApiError');
const { authenticateToken, loadActiveUser } = require('../middleware/auth');
const hub = require('./hub');
const { registerChatHandlers } = require('./chat');

/** Chat payloads are small (1000 characters max); reject anything much larger. */
const MAX_PAYLOAD_BYTES = 16 * 1024;

async function authenticateSocket(socket, next) {
  try {
    const token = socket.handshake.auth?.token;
    if (typeof token !== 'string' || token.length === 0) throw ApiError.unauthorized();
    const { userId } = authenticateToken(token);
    socket.data.user = await loadActiveUser(userId);
    next();
  } catch (err) {
    const known = err instanceof ApiError;
    if (!known) logger.error({ err }, 'Socket authentication failed unexpectedly');
    const error = new Error(known ? err.message : 'Could not authenticate');
    error.data = { code: known ? err.code : 'INTERNAL_ERROR' };
    next(error);
  }
}

function createSocketServer(httpServer) {
  const io = new Server(httpServer, {
    cors: { origin: env.CORS_ORIGINS },
    serveClient: false,
    maxHttpBufferSize: MAX_PAYLOAD_BYTES,
  });

  io.use(authenticateSocket);

  io.on('connection', (socket) => {
    const userId = socket.data.user.id;
    socket.join(hub.userRoom(userId));
    registerChatHandlers(socket);
    logger.debug({ userId }, 'Socket connected');
    socket.on('disconnect', (reason) => logger.debug({ userId, reason }, 'Socket disconnected'));
  });

  hub.attach(io);
  return io;
}

module.exports = { createSocketServer, MAX_PAYLOAD_BYTES };
