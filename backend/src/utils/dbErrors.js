'use strict';

/** Turns low-level MySQL connection errors into an actionable hint for CLI scripts. */
function describeDbError(err, env) {
  const { DB_HOST: host, DB_PORT: port, DB_USER: user, DB_NAME: database } = env;
  switch (err.code) {
    case 'ECONNREFUSED':
      return `Cannot reach MySQL at ${host}:${port}. Is the MySQL service (or Docker container) running?`;
    case 'ER_ACCESS_DENIED_ERROR':
      return `MySQL rejected user "${user}". Check DB_USER and DB_PASSWORD in backend/.env, and that the user exists (see backend/db/create_local_db_user.sql).`;
    case 'ER_DBACCESS_DENIED_ERROR':
      return `User "${user}" has no access to database "${database}". Grant it with backend/db/create_local_db_user.sql.`;
    case 'ER_BAD_DB_ERROR':
      return `Database "${database}" does not exist. Run \`npm run migrate\` first.`;
    case 'ENOTFOUND':
      return `Unknown MySQL host "${host}". Check DB_HOST in backend/.env.`;
    default:
      return err.message;
  }
}

module.exports = { describeDbError };
