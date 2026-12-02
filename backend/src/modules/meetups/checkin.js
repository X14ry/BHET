'use strict';

/**
 * Safety check-in: 60 minutes after an ACCEPTED meetup starts, both people
 * are asked "Are you safe?" (Socket.IO `meetup:checkin` + push when FCM is
 * on). The app answers with "Mark completed" (PATCH /meetups/:id COMPLETE)
 * or "I need help" (safety tips + share the plan with a trusted contact).
 *
 * Each plan is claimed with a conditional UPDATE, so it is sent once even if
 * two server instances sweep at the same time.
 */
const logger = require('../../config/logger');
const hub = require('../../sockets/hub');
const notifications = require('../notifications/push');
const feed = require('../notifications/feed');
const repo = require('./repo');

const CHECKIN_DELAY_MINUTES = 60;
const SWEEP_BATCH = 100;
const SWEEP_INTERVAL_MS = 60_000;

/** Sends due check-ins; returns how many were sent. */
async function runCheckinSweep() {
  const due = await repo.dueForCheckin(CHECKIN_DELAY_MINUTES, SWEEP_BATCH);
  let sent = 0;
  for (const plan of due) {
    if (!(await repo.claimCheckin(plan.id))) continue;
    const userIds = [plan.user_a_id, plan.user_b_id];
    hub.emitToUsers(userIds, 'meetup:checkin', {
      meetupId: plan.id,
      connectionId: plan.connection_id,
    });
    await feed.recordCheckin({ meetupId: plan.id, connectionId: plan.connection_id, userIds });
    notifications.safetyCheckin({ meetupId: plan.id, userIds });
    sent += 1;
  }
  return sent;
}

/** Starts the minute-by-minute sweep; returns a stop function. */
function startCheckinScheduler(intervalMs = SWEEP_INTERVAL_MS) {
  const timer = setInterval(() => {
    runCheckinSweep().catch((err) => logger.error({ err }, 'Safety check-in sweep failed'));
  }, intervalMs);
  timer.unref();
  return () => clearInterval(timer);
}

module.exports = { CHECKIN_DELAY_MINUTES, runCheckinSweep, startCheckinScheduler };
