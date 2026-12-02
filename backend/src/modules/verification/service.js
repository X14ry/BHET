'use strict';

/**
 * Demo identity verification: NOT real ID checking (no image or document is
 * uploaded or stored). The user confirms two steps (selfie, photo ID) and
 * submits; the status is then PENDING until a moderator sets VERIFIED or
 * REJECTED (PATCH /admin/users/:id/verification). Every DTO says `demo: true`
 * so clients label it.
 *
 *   NOT_STARTED --steps + submit--> PENDING --admin--> VERIFIED
 *                                           \--admin--> REJECTED --steps + submit--> PENDING
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const repo = require('./repo');

const STEPS = Object.freeze(Object.keys(repo.STEP_COLUMNS));
const REVIEW_STATUSES = Object.freeze(['VERIFIED', 'REJECTED']);

function toDto(row) {
  return {
    status: row?.status ?? 'NOT_STARTED',
    selfieDoneAt: row?.selfie_done_at ?? null,
    idDocumentDoneAt: row?.id_document_done_at ?? null,
    submittedAt: row?.submitted_at ?? null,
    reviewedAt: row?.reviewed_at ?? null,
    demo: true,
  };
}

function assertEditable(row) {
  if (row.status === 'PENDING') {
    throw ApiError.conflict(
      'Your verification is being reviewed. You can change it after the review.',
      'VERIFICATION_PENDING',
    );
  }
  if (row.status === 'VERIFIED') {
    throw ApiError.conflict('You are already verified.', 'ALREADY_VERIFIED');
  }
}

async function get(userId) {
  return toDto(await repo.find(userId));
}

async function completeStep(userId, step) {
  await withTransaction(async (db) => {
    const row = await repo.findForUpdate(userId, db);
    assertEditable(row);
    await repo.markStep(userId, step, db);
  });
  return get(userId);
}

async function submit(userId) {
  await withTransaction(async (db) => {
    const row = await repo.findForUpdate(userId, db);
    if (row.status === 'PENDING') return; // idempotent
    assertEditable(row);
    if (!row.selfie_done_at || !row.id_document_done_at) {
      throw ApiError.unprocessable(
        'Finish both steps (selfie and photo ID) before you submit.',
        'VERIFICATION_INCOMPLETE',
      );
    }
    await repo.submit(userId, db);
  });
  return get(userId);
}

/** Moderator decision on a PENDING request. Audited. */
async function review(adminId, userId, status) {
  if (adminId === userId) {
    throw ApiError.unprocessable('You cannot review your own verification', 'CANNOT_MODERATE_SELF');
  }
  await withTransaction(async (db) => {
    const row = await repo.find(userId, db);
    if (!row || row.status !== 'PENDING') {
      throw ApiError.conflict(
        'This user has no verification waiting for review',
        'VERIFICATION_NOT_PENDING',
      );
    }
    await repo.review(userId, status, adminId, db);
    await logAudit(
      {
        actorId: adminId,
        action: AUDIT_ACTIONS.VERIFICATION_REVIEW,
        entity: 'user',
        entityId: userId,
      },
      db,
    );
  });
  return { userId, ...(await get(userId)) };
}

module.exports = { STEPS, REVIEW_STATUSES, toDto, get, completeStep, submit, review };
