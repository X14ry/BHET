'use strict';

/**
 * POST /interactions: LIKE, PASS or HIDE another user.
 *
 * - A mutual LIKE creates exactly one connection, inside one READ COMMITTED
 *   transaction. Both users' rows are locked in id order first, so when two
 *   people like each other at the same moment the second transaction waits,
 *   then sees the first like and creates the connection. INSERT IGNORE on the
 *   UNIQUE pair key is a second safety net. (REPEATABLE READ would make
 *   unrelated pairs deadlock on gap locks; see tests/interactions.test.js.)
 * - Interactions are final, with one exception: HIDE can replace an earlier
 *   LIKE or PASS (a safety action must always work). Hiding someone you are
 *   connected with also unmatches the connection.
 * - Repeating the same interaction is idempotent.
 * - At most 100 LIKEs per rolling 24 hours per user.
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const safetyRepo = require('../safety/repo');
const { assertProfileComplete } = require('../profiles/service');
const connectionsRepo = require('../connections/repo');
const connectionsService = require('../connections/service');
const repo = require('./repo');

const DAILY_LIKE_LIMIT = 100;

const userNotFound = () => ApiError.notFound('User not found', 'USER_NOT_FOUND');

/** Same intention: that one. Different (an "ANY" filter matched them): the lower-commitment FRIENDS. */
function connectionIntention(a, b) {
  return a === b ? a : 'FRIENDS';
}

async function checkTarget(fromUserId, toUserId, type, db) {
  if (fromUserId === toUserId) {
    throw ApiError.unprocessable('You cannot interact with yourself', 'CANNOT_INTERACT_WITH_SELF');
  }
  const target = await repo.findTarget(toUserId, db);
  const needsProfile = type !== 'HIDE';
  if (
    !target ||
    target.status !== 'ACTIVE' ||
    !target.email_verified ||
    (needsProfile && !target.profile_complete) ||
    (await safetyRepo.isBlockedEitherWay(fromUserId, toUserId, db))
  ) {
    // Blocked, suspended and missing users all look the same.
    throw userNotFound();
  }
  return target;
}

async function interact(fromUserId, { toUserId, type }) {
  const actorProfile = type === 'HIDE' ? null : await assertProfileComplete(fromUserId);

  const outcome = await withTransaction(
    async (db) => {
      await repo.lockPair(fromUserId, toUserId, db);
      const target = await checkTarget(fromUserId, toUserId, type, db);

      const existing = await repo.findInteraction(fromUserId, toUserId, db);
      if (existing && existing.type !== type) {
        if (type !== 'HIDE') {
          throw ApiError.conflict(
            `You already chose ${existing.type} for this person`,
            'ALREADY_INTERACTED',
          );
        }
        await repo.updateInteractionType(existing.id, 'HIDE', db);
      } else if (!existing) {
        if (type === 'LIKE' && (await repo.countRecentLikes(fromUserId, db)) >= DAILY_LIKE_LIMIT) {
          throw new ApiError(
            429,
            'LIKE_LIMIT_REACHED',
            `You can send up to ${DAILY_LIKE_LIMIT} likes per day. Try again tomorrow.`,
          );
        }
        await repo.insertInteraction(fromUserId, toUserId, type, db);
      }

      const connection = await connectionsRepo.findByPair(fromUserId, toUserId, db);

      if (type === 'HIDE') {
        const removed =
          connection && connection.status === 'ACTIVE'
            ? await connectionsService.unmatch(fromUserId, connection.id, db)
            : null;
        return { matched: false, removed };
      }
      if (type === 'PASS') return { matched: false };

      // LIKE
      if (connection)
        return { matched: connection.status === 'ACTIVE', connectionId: connection.id };
      const reverse = await repo.findInteraction(toUserId, fromUserId, db);
      if (!reverse || reverse.type !== 'LIKE') return { matched: false };

      await connectionsRepo.insertIfAbsent(
        fromUserId,
        toUserId,
        connectionIntention(actorProfile.intention, target.intention),
        db,
      );
      const created = await connectionsRepo.findByPair(fromUserId, toUserId, db);
      return { matched: true, connectionId: created.id, isNew: true };
    },
    { isolation: 'READ COMMITTED' },
  );

  // Real-time notices go out only after the commit.
  connectionsService.announceRemoved(outcome.removed);
  if (!outcome.matched) return { matched: false };
  if (outcome.isNew)
    await connectionsService.announceNew(outcome.connectionId, [fromUserId, toUserId]);
  return {
    matched: true,
    connection: await connectionsService.getConnection(fromUserId, outcome.connectionId),
  };
}

module.exports = { DAILY_LIKE_LIMIT, connectionIntention, interact };
