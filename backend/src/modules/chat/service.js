'use strict';

/**
 * Chat between the two users of an ACTIVE connection. Used by the REST routes
 * and by the Socket.IO handlers, so both paths apply the same rules:
 *   - only the two participants, only while the connection and both accounts
 *     are ACTIVE and no block exists (anything else: 404 CONNECTION_NOT_FOUND)
 *   - bodies cleaned and limited to 1000 characters (see chat/schema.js)
 *   - a retried send with the same clientId is stored once
 * Every new message and read receipt is pushed to both users' sockets.
 */
const ApiError = require('../../utils/ApiError');
const hub = require('../../sockets/hub');
const safetyRepo = require('../safety/repo');
const notifications = require('../notifications/push');
const feed = require('../notifications/feed');
const repo = require('./repo');

const notFound = () => ApiError.notFound('Connection not found', 'CONNECTION_NOT_FOUND');

function toMessageDto(row) {
  return {
    id: row.id,
    connectionId: row.connection_id,
    senderId: row.sender_id,
    body: row.body,
    clientId: row.client_id,
    createdAt: row.created_at,
    readAt: row.read_at,
  };
}

/** Returns { id, otherId } or throws 404. */
async function assertActiveParticipant(userId, connectionId) {
  const row = await repo.findActiveConnectionFor(connectionId, userId);
  if (!row || (await safetyRepo.isBlockedEitherWay(userId, row.other_id))) throw notFound();
  return { id: row.id, otherId: row.other_id };
}

/**
 * Oldest-to-newest page, ending just before `before` (a message id) or at the
 * newest message. `nextBefore` is the id to pass for the next (older) page.
 */
async function listMessages(userId, connectionId, { limit, before }) {
  await assertActiveParticipant(userId, connectionId);
  const rows = await repo.listMessages(connectionId, { limit: limit + 1, beforeId: before });
  const hasMore = rows.length > limit;
  const page = rows.slice(0, limit).reverse();
  return {
    messages: page.map(toMessageDto),
    nextBefore: hasMore ? page[0].id : null,
  };
}

/** Returns { message, created }. `created` is false for a retry of an earlier send. */
async function sendMessage(userId, connectionId, { body, clientId }) {
  const connection = await assertActiveParticipant(userId, connectionId);

  if (clientId) {
    const earlier = await repo.findBySenderClientId(userId, clientId);
    if (earlier) {
      if (earlier.connection_id !== connection.id) {
        throw ApiError.conflict('clientId was already used for another chat', 'CLIENT_ID_REUSED');
      }
      return { message: toMessageDto(earlier), created: false };
    }
  }

  let id;
  try {
    id = await repo.insertMessage({
      connectionId: connection.id,
      senderId: userId,
      body,
      clientId: clientId ?? null,
    });
  } catch (err) {
    // Two retries raced past the lookup above; the UNIQUE (sender_id, client_id) key kept one.
    if (err.code === 'ER_DUP_ENTRY' && clientId) {
      const earlier = await repo.findBySenderClientId(userId, clientId);
      return { message: toMessageDto(earlier), created: false };
    }
    throw err;
  }

  const message = toMessageDto(await repo.findById(id));
  hub.emitToUsers([userId, connection.otherId], 'chat:message', message);
  await feed.recordMessage({
    connectionId: connection.id,
    senderId: userId,
    recipientId: connection.otherId,
  });
  notifications.newMessage({
    connectionId: connection.id,
    senderId: userId,
    recipientId: connection.otherId,
  });
  return { message, created: true };
}

/**
 * Read receipt: marks the other user's messages as read (all, or up to
 * `upToMessageId`) and tells both users, so the sender's app can show "Seen".
 */
async function markRead(userId, connectionId, { upToMessageId } = {}) {
  const connection = await assertActiveParticipant(userId, connectionId);
  const result = await repo.markRead(connection.id, userId, upToMessageId);
  await feed.markChatRead(userId, connection.id);
  const receipt = {
    connectionId: connection.id,
    readerId: userId,
    upToMessageId: result.lastReadId,
    readAt: result.readAt,
    updated: result.updated,
  };
  if (result.updated > 0) {
    hub.emitToUsers([userId, connection.otherId], 'chat:read', receipt);
  }
  return receipt;
}

module.exports = { toMessageDto, assertActiveParticipant, listMessages, sendMessage, markRead };
