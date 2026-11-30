'use strict';

/**
 * Chat events for one authenticated socket. Every event is validated with the
 * same zod schemas as REST and answered through the acknowledgement callback:
 *   { ok: true, ...result }  or  { ok: false, error: { code, message, details? } }
 *
 * Client -> server        Server -> client
 *   chat:join {connectionId}                       chat:message  (new message, to both users)
 *   chat:leave {connectionId}                      chat:typing   (to the other user's open chat)
 *   chat:send {connectionId, body, clientId?}      chat:read     (read receipt, to both users)
 *   chat:typing {connectionId, isTyping}           connection:new / connection:removed
 *   chat:read {connectionId, upToMessageId?}
 */
const { ZodError } = require('zod');
const ApiError = require('../utils/ApiError');
const logger = require('../config/logger');
const { MESSAGE_LIMIT } = require('../middleware/rateLimit');
const chatService = require('../modules/chat/service');
const schema = require('../modules/chat/schema');
const { connectionRoom } = require('./hub');
const { createSlidingWindow } = require('./rateLimiter');

function toSocketError(err, socket) {
  if (err instanceof ApiError) {
    const error = { code: err.code, message: err.message };
    if (err.details !== undefined) error.details = err.details;
    return error;
  }
  if (err instanceof ZodError) {
    return {
      code: 'VALIDATION_ERROR',
      message: 'Some fields are invalid',
      details: err.issues.map((issue) => ({ path: issue.path.join('.'), message: issue.message })),
    };
  }
  logger.error({ err, userId: socket.data.user.id }, 'Unhandled socket error');
  return { code: 'INTERNAL_ERROR', message: 'Something went wrong. Please try again.' };
}

/** Registers `event` with payload validation and a uniform acknowledgement. */
function handle(socket, event, payloadSchema, handler) {
  socket.on(event, async (payload, ack) => {
    // Clients may omit the payload and pass only a callback.
    if (typeof payload === 'function') {
      ack = payload;
      payload = undefined;
    }
    const reply = typeof ack === 'function' ? ack : () => {};
    try {
      const data = payloadSchema.parse(payload ?? {});
      reply({ ok: true, ...(await handler(data)) });
    } catch (err) {
      reply({ ok: false, error: toSocketError(err, socket) });
    }
  });
}

function registerChatHandlers(socket) {
  const userId = socket.data.user.id;
  const allowSend = createSlidingWindow(MESSAGE_LIMIT);

  handle(socket, 'chat:join', schema.socketJoin, async ({ connectionId }) => {
    // Room membership is granted only after the database confirms this user may see the chat.
    await chatService.assertActiveParticipant(userId, connectionId);
    await socket.join(connectionRoom(connectionId));
    return { connectionId };
  });

  handle(socket, 'chat:leave', schema.socketJoin, async ({ connectionId }) => {
    await socket.leave(connectionRoom(connectionId));
    return { connectionId };
  });

  handle(socket, 'chat:send', schema.socketSend, async ({ connectionId, body, clientId }) => {
    if (!allowSend()) {
      throw ApiError.tooManyRequests('You are sending messages too fast. Please slow down.');
    }
    // Checks participation, connection state and blocks on every message, not only at join.
    const { message, created } = await chatService.sendMessage(userId, connectionId, {
      body,
      clientId,
    });
    return { message, created };
  });

  handle(socket, 'chat:typing', schema.socketTyping, async ({ connectionId, isTyping }) => {
    const room = connectionRoom(connectionId);
    if (!socket.rooms.has(room)) {
      throw ApiError.forbidden('Join the chat before sending typing updates', 'NOT_JOINED');
    }
    socket.to(room).emit('chat:typing', { connectionId, userId, isTyping });
    return {};
  });

  handle(socket, 'chat:read', schema.socketRead, async ({ connectionId, upToMessageId }) => {
    const receipt = await chatService.markRead(userId, connectionId, { upToMessageId });
    return { receipt };
  });
}

module.exports = { registerChatHandlers, toSocketError };
