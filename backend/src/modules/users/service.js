'use strict';

const { ageOn } = require('../../utils/age');

/**
 * The account as its owner sees it. Never includes the password hash. Other
 * users never get this shape (they see profile cards without email or DOB).
 */
function toAccountDto(row) {
  return {
    id: row.id,
    email: row.email,
    role: row.role,
    status: row.status,
    emailVerified: Boolean(row.email_verified),
    dateOfBirth: row.date_of_birth,
    age: ageOn(row.date_of_birth),
    createdAt: row.created_at,
  };
}

module.exports = { toAccountDto };
