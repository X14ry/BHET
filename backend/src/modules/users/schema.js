'use strict';

const { z } = require('zod');

/** Deleting the account needs the current password, even with a valid access token. */
const deleteAccount = z.strictObject({
  password: z.string({ error: 'Password is required' }).min(1, { error: 'Password is required' }),
});

module.exports = { deleteAccount };
