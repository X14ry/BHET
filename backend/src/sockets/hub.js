'use strict';

/**
 * Realtime hub: the only way services push events to clients.
 *
 * Rooms:
 *   user:<id>        every socket of that user (joined automatically on connect)
 *   connection:<id>  sockets that opened that chat (joined via chat:join, authorised)
 *
 * Emitting to several rooms in one call delivers each event once per socket,
 * even if a socket is in more than one of them. When no Socket.IO server is
 * attached (REST-only tests, scripts), every emit is a no-op.
 */
let io = null;

function attach(server) {
  io = server;
}

function detach() {
  io = null;
}

const userRoom = (userId) => `user:${userId}`;
const connectionRoom = (connectionId) => `connection:${connectionId}`;

/** Sends `event` to every socket of every listed user. */
function emitToUsers(userIds, event, payload) {
  if (!io || userIds.length === 0) return;
  io.to(userIds.map(userRoom)).emit(event, payload);
}

/** Removes every socket from a chat room, e.g. after an unmatch, so typing updates stop. */
function closeConnectionRoom(connectionId) {
  if (!io) return;
  io.in(connectionRoom(connectionId)).socketsLeave(connectionRoom(connectionId));
}

/** Drops every live socket of a user (suspension, account deletion). */
function disconnectUser(userId) {
  if (!io) return;
  io.in(userRoom(userId)).disconnectSockets(true);
}

module.exports = {
  attach,
  detach,
  userRoom,
  connectionRoom,
  emitToUsers,
  closeConnectionRoom,
  disconnectUser,
};
