'use strict';

/**
 * Meetup planner: only between the two users of an ACTIVE connection, only at
 * a seeded public venue. See stateMachine.js for the lifecycle.
 * Every change notifies the other person (Socket.IO `meetup:updated` + push).
 */
const { env } = require('../../config/env');
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const hub = require('../../sockets/hub');
const chatService = require('../chat/service');
const venuesRepo = require('../venues/repo');
const profilesRepo = require('../profiles/repo');
const notifications = require('../notifications/push');
const feed = require('../notifications/feed');
const { nextStatus, allowedActions } = require('./stateMachine');
const { buildShareText } = require('./shareText');
const repo = require('./repo');

const notFound = () => ApiError.notFound('Meetup plan not found', 'MEETUP_NOT_FOUND');

const otherUserOf = (plan, userId) => (plan.user_a_id === userId ? plan.user_b_id : plan.user_a_id);
const isParticipant = (plan, userId) => plan.user_a_id === userId || plan.user_b_id === userId;

/** The plan as `viewerId` sees it, including which buttons they may press now. */
function toPlanDto(row, viewerId) {
  const dto = {
    id: row.id,
    connectionId: row.connection_id,
    proposedBy: row.proposed_by,
    proposedByMe: row.proposed_by === viewerId,
    venue: {
      id: row.venue_id,
      name: row.venue_name,
      category: row.venue_category,
      publicNote: row.venue_public_note,
      area: { id: row.area_id, name: row.area_name, city: row.area_city },
    },
    scheduledAt: row.scheduled_at,
    note: row.note,
    status: row.status,
    parentPlanId: row.parent_plan_id,
    respondedAt: row.responded_at,
    createdAt: row.created_at,
    allowedActions: row.connection_status === 'ACTIVE' ? allowedActions(row, viewerId) : [],
  };
  if (row.other_id !== undefined) {
    dto.otherUser = { userId: row.other_id, displayName: row.other_display_name };
  }
  return dto;
}

/** After a commit: both users get their own view over Socket.IO; the other one also gets a push. */
async function announce(planId, actorId) {
  const plan = await repo.findById(planId);
  const otherId = otherUserOf(plan, actorId);
  for (const userId of [actorId, otherId]) {
    hub.emitToUsers([userId], 'meetup:updated', toPlanDto(plan, userId));
  }
  const event = {
    meetupId: plan.id,
    connectionId: plan.connection_id,
    status: plan.status,
    actorId,
    recipientId: otherId,
  };
  await feed.recordMeetup(event);
  notifications.meetupUpdate(event);
  return plan;
}

async function propose(userId, connectionId, { venueId, scheduledAt, note, replacesPlanId }) {
  const connection = await chatService.assertActiveParticipant(userId, connectionId);
  const venue = await venuesRepo.findById(venueId);
  if (!venue || !venue.is_active) {
    throw ApiError.unprocessable('Choose a venue from the list', 'UNKNOWN_VENUE', [
      { path: 'venueId', message: 'Unknown or inactive venue' },
    ]);
  }

  const { planId, replaced } = await withTransaction(async (db) => {
    await repo.lockConnection(connection.id, db);
    const open = await repo.findOpenProposal(connection.id, db);
    let replacedPlan = null;
    if (replacesPlanId) {
      if (!open || open.id !== replacesPlanId) {
        throw ApiError.conflict(
          'Only the current open proposal of this chat can be changed',
          'PLAN_NOT_REPLACEABLE',
        );
      }
      // Changing your own proposal withdraws it; changing theirs declines it.
      await repo.setStatus(open.id, open.proposed_by === userId ? 'CANCELLED' : 'DECLINED', db);
      replacedPlan = open.id;
    } else if (open) {
      throw new ApiError(
        409,
        'PLAN_PENDING',
        'There is already an open proposal. Answer it, or propose a change to it.',
        [{ path: 'replacesPlanId', message: `Open plan id: ${open.id}` }],
      );
    }
    const id = await repo.insertPlan(
      {
        connectionId: connection.id,
        proposedBy: userId,
        venueId,
        scheduledAt,
        note: note ?? null,
        parentPlanId: replacedPlan,
      },
      db,
    );
    return { planId: id, replaced: replacedPlan };
  });

  if (replaced) {
    const old = await repo.findById(replaced);
    for (const id of [old.user_a_id, old.user_b_id]) {
      hub.emitToUsers([id], 'meetup:updated', toPlanDto(old, id));
    }
  }
  return toPlanDto(await announce(planId, userId), userId);
}

async function listForConnection(userId, connectionId) {
  const connection = await chatService.assertActiveParticipant(userId, connectionId);
  return (await repo.listForConnection(connection.id)).map((row) => toPlanDto(row, userId));
}

async function listMine(userId, { status }) {
  return (await repo.listForUser(userId, { statuses: status })).map((row) =>
    toPlanDto(row, userId),
  );
}

/** Loads a plan the user takes part in, in an ACTIVE connection; anything else is 404. */
async function loadOwnPlan(userId, meetupId, db, options) {
  const plan = await repo.findById(meetupId, db, options);
  if (!plan || !isParticipant(plan, userId) || plan.connection_status !== 'ACTIVE')
    throw notFound();
  return plan;
}

async function getPlan(userId, meetupId) {
  return toPlanDto(await loadOwnPlan(userId, meetupId), userId);
}

async function act(userId, meetupId, action) {
  await withTransaction(async (db) => {
    const plan = await loadOwnPlan(userId, meetupId, db, { forUpdate: true });
    const status = nextStatus(plan, action, userId);
    await repo.setStatus(plan.id, status, db);
  });
  return toPlanDto(await announce(meetupId, userId), userId);
}

async function shareText(userId, meetupId) {
  const plan = await loadOwnPlan(userId, meetupId);
  if (plan.status !== 'ACCEPTED') {
    throw ApiError.conflict('Only an accepted plan can be shared', 'SHARE_NOT_AVAILABLE');
  }
  const [me, partner] = await Promise.all([
    profilesRepo.findProfile(userId),
    profilesRepo.findProfile(otherUserOf(plan, userId)),
  ]);
  return buildShareText({
    sharerName: me?.display_name || 'A BHET user',
    partnerName: partner?.display_name || 'a BHET user',
    venue: {
      name: plan.venue_name,
      category: plan.venue_category,
      areaName: plan.area_name,
      city: plan.area_city,
    },
    scheduledAt: plan.scheduled_at,
    note: plan.note,
    timeZone: env.APP_TIMEZONE,
  });
}

module.exports = { toPlanDto, propose, listForConnection, listMine, getPlan, act, shareText };
