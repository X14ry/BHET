'use strict';

/**
 * Use after requireAuth. The role comes from the database (requireAuth reloads
 * it on every request), so a demoted admin loses access immediately.
 */
const ApiError = require('../utils/ApiError');

function requireAdmin(req, res, next) {
  if (req.user?.role !== 'ADMIN') {
    next(ApiError.forbidden('Moderator access only', 'ADMIN_ONLY'));
    return;
  }
  next();
}

module.exports = requireAdmin;
