'use strict';

/**
 * Meetup plan lifecycle. Pure functions, no database, so every rule is unit-testable.
 *
 *              ACCEPT (other person, before the time)
 *   PROPOSED ───────────────────────────────▶ ACCEPTED ──COMPLETE (either, after the time)──▶ COMPLETED
 *      │  DECLINE (other person)                 │
 *      ├────────────────────────▶ DECLINED       │ CANCEL (either)
 *      │  CANCEL (proposer)                      ▼
 *      └────────────────────────────────────▶ CANCELLED
 *
 * "Propose a change" is a new PROPOSED plan that replaces the open one
 * (the replaced plan becomes DECLINED, or CANCELLED if it was your own).
 * DECLINED, CANCELLED and COMPLETED are final.
 */
const ApiError = require('../../utils/ApiError');

const ACTIONS = Object.freeze(['ACCEPT', 'DECLINE', 'CANCEL', 'COMPLETE']);

const RULES = {
  ACCEPT: { from: ['PROPOSED'], to: 'ACCEPTED' },
  DECLINE: { from: ['PROPOSED'], to: 'DECLINED' },
  CANCEL: { from: ['PROPOSED', 'ACCEPTED'], to: 'CANCELLED' },
  COMPLETE: { from: ['ACCEPTED'], to: 'COMPLETED' },
};

/** Who may perform `action` on `plan` ({ status, proposed_by }). */
function actorAllowed(plan, action, actorId) {
  const isProposer = plan.proposed_by === actorId;
  switch (action) {
    case 'ACCEPT':
    case 'DECLINE':
      return !isProposer; // you can't answer your own proposal
    case 'CANCEL':
      return plan.status === 'ACCEPTED' || isProposer; // an open proposal is withdrawn by its author
    case 'COMPLETE':
      return true;
    default:
      return false;
  }
}

/**
 * Returns the next status or throws:
 *   409 INVALID_TRANSITION  the action doesn't apply to the current status
 *   403 NOT_ALLOWED         the action applies, but not for this person
 *   409 PLAN_EXPIRED        accepting a plan whose time has passed
 *   409 TOO_EARLY           completing a plan before its time
 */
function nextStatus(plan, action, actorId, now = new Date()) {
  const rule = RULES[action];
  if (!rule || !rule.from.includes(plan.status)) {
    throw ApiError.conflict(
      `A ${plan.status.toLowerCase()} plan cannot be changed with ${action}`,
      'INVALID_TRANSITION',
    );
  }
  if (!actorAllowed(plan, action, actorId)) {
    const message =
      action === 'CANCEL'
        ? 'Only the person who proposed this plan can withdraw it'
        : 'Only the other person can answer this proposal';
    throw ApiError.forbidden(message, 'NOT_ALLOWED');
  }
  const scheduled = new Date(plan.scheduled_at);
  if (action === 'ACCEPT' && scheduled <= now) {
    throw ApiError.conflict('This plan is in the past. Propose a new time.', 'PLAN_EXPIRED');
  }
  if (action === 'COMPLETE' && scheduled > now) {
    throw ApiError.conflict('You can mark a meetup completed after it starts', 'TOO_EARLY');
  }
  return rule.to;
}

/** The actions this person could take now (drives the app's buttons). */
function allowedActions(plan, actorId, now = new Date()) {
  return ACTIONS.filter((action) => {
    try {
      nextStatus(plan, action, actorId, now);
      return true;
    } catch {
      return false;
    }
  });
}

module.exports = { ACTIONS, nextStatus, allowedActions };
