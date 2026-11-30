'use strict';

/**
 * Safety toolkit: block, unblock, report.
 *
 * A block (in one transaction, serialised with likes on the same pair):
 *   - hides the two users from each other everywhere (discovery, interactions,
 *     chat, meetups all check `blocks`),
 *   - sets their connection to BLOCKED and cancels open meetup plans,
 *   - is audited, and the connection disappears live from both apps. The blocked
 *     person sees it end like an unmatch; the block itself is not revealed.
 * Unblocking removes the block only; the connection stays ended.
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const interactionsRepo = require('../interactions/repo');
const connectionsService = require('../connections/service');
const repo = require('./repo');

const REPORTS_PER_HOUR = 5;

const userNotFound = () => ApiError.notFound('User not found', 'USER_NOT_FOUND');

/** Runs inside `db`; returns the ended connection to announce after commit (or null). */
async function blockInTransaction(blockerId, blockedId, db) {
  if (blockerId === blockedId) {
    throw ApiError.unprocessable('You cannot block yourself', 'CANNOT_BLOCK_SELF');
  }
  await interactionsRepo.lockPair(blockerId, blockedId, db);
  if (!(await repo.userExists(blockedId, db))) throw userNotFound();
  const created = await repo.insertBlock(blockerId, blockedId, db);
  const ended = await connectionsService.endForBlock(blockerId, blockedId, db);
  if (created) {
    await logAudit(
      { actorId: blockerId, action: AUDIT_ACTIONS.BLOCK, entity: 'user', entityId: blockedId },
      db,
    );
  }
  return ended;
}

/** Idempotent: blocking twice is fine. */
async function block(blockerId, blockedId) {
  const ended = await withTransaction((db) => blockInTransaction(blockerId, blockedId, db), {
    isolation: 'READ COMMITTED',
  });
  connectionsService.announceRemoved(ended);
  return { userId: blockedId, blocked: true };
}

/** Idempotent: unblocking someone who isn't blocked is fine. */
async function unblock(blockerId, blockedId) {
  await withTransaction(async (db) => {
    if (await repo.deleteBlock(blockerId, blockedId, db)) {
      await logAudit(
        { actorId: blockerId, action: AUDIT_ACTIONS.UNBLOCK, entity: 'user', entityId: blockedId },
        db,
      );
    }
  });
}

async function listBlocks(blockerId) {
  return (await repo.listBlocked(blockerId)).map((row) => ({
    userId: row.blocked_id,
    displayName: row.display_name,
    blockedAt: row.created_at,
  }));
}

/**
 * Files a report for moderators (max 5 per hour per user). `connectionId`,
 * if given, must be a connection between the two users. With `alsoBlock`,
 * the reported user is blocked in the same transaction.
 */
async function report(reporterId, { userId, connectionId, reason, details, alsoBlock }) {
  if (reporterId === userId) {
    throw ApiError.unprocessable('You cannot report yourself', 'CANNOT_REPORT_SELF');
  }
  const { reportId, ended } = await withTransaction(
    async (db) => {
      await interactionsRepo.lockPair(reporterId, userId, db);
      if (!(await repo.userExists(userId, db))) throw userNotFound();
      if ((await repo.countRecentReports(reporterId, db)) >= REPORTS_PER_HOUR) {
        throw new ApiError(
          429,
          'REPORT_LIMIT_REACHED',
          `You can send up to ${REPORTS_PER_HOUR} reports per hour. Our team reviews every report.`,
        );
      }
      if (connectionId && !(await repo.connectionBetween(connectionId, reporterId, userId, db))) {
        throw ApiError.unprocessable(
          'That chat is not between you and this person',
          'INVALID_CONNECTION',
          [{ path: 'connectionId', message: 'Not a connection between you and this user' }],
        );
      }
      const id = await repo.insertReport(
        {
          reporterId,
          reportedId: userId,
          connectionId: connectionId ?? null,
          reason,
          details: details ?? null,
        },
        db,
      );
      await logAudit(
        { actorId: reporterId, action: AUDIT_ACTIONS.REPORT, entity: 'report', entityId: id },
        db,
      );
      const endedConnection = alsoBlock ? await blockInTransaction(reporterId, userId, db) : null;
      return { reportId: id, ended: endedConnection };
    },
    { isolation: 'READ COMMITTED' },
  );
  connectionsService.announceRemoved(ended);
  return { id: reportId, status: 'OPEN', blocked: Boolean(alsoBlock) };
}

module.exports = { REPORTS_PER_HOUR, block, unblock, listBlocks, report };
