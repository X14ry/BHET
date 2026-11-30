'use strict';

/**
 * Up to 3 trusted contacts per user (name + phone and/or email). They are
 * never contacted by BHET: the app only uses them as suggestions when the
 * user shares a meetup plan through the phone's share sheet.
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const repo = require('./repo');

const MAX_TRUSTED_CONTACTS = 3;

function toDto(row) {
  return {
    id: row.id,
    name: row.name,
    phone: row.phone,
    email: row.email,
    createdAt: row.created_at,
  };
}

async function list(userId) {
  return (await repo.listForUser(userId)).map(toDto);
}

async function create(userId, { name, phone, email }) {
  const row = await withTransaction(async (db) => {
    await repo.lockUser(userId, db);
    if ((await repo.countForUser(userId, db)) >= MAX_TRUSTED_CONTACTS) {
      throw ApiError.conflict(
        `You can save up to ${MAX_TRUSTED_CONTACTS} trusted contacts. Remove one first.`,
        'TRUSTED_CONTACT_LIMIT',
      );
    }
    return repo.insert(userId, { name, phone: phone ?? null, email: email ?? null }, db);
  });
  return toDto(row);
}

async function remove(userId, contactId) {
  if (!(await repo.remove(userId, contactId))) {
    throw ApiError.notFound('Trusted contact not found', 'TRUSTED_CONTACT_NOT_FOUND');
  }
}

module.exports = { MAX_TRUSTED_CONTACTS, list, create, remove };
