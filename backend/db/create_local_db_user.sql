-- create_local_db_user.sql
-- For a LOCAL MySQL 8 install only (Docker Compose does this for you).
-- Run once as the MySQL root user, after replacing the password below with
-- the same value you put in DB_PASSWORD in backend/.env:
--
--   Windows: open "MySQL 8.0 Command Line Client", enter the root password, then
--            source C:/path/to/bhet/backend/db/create_local_db_user.sql
--   macOS/Linux: mysql -u root -p < backend/db/create_local_db_user.sql
--
-- Creates the app user plus the dev database (bhet) and test database (bhet_test).
-- Rerunning this script also resets both app-user passwords to the configured value.

CREATE DATABASE IF NOT EXISTS bhet CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
CREATE DATABASE IF NOT EXISTS bhet_test CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

CREATE USER IF NOT EXISTS 'bhet_app'@'localhost' IDENTIFIED BY 'REPLACE_WITH_DB_PASSWORD_FROM_ENV';
CREATE USER IF NOT EXISTS 'bhet_app'@'127.0.0.1' IDENTIFIED BY 'REPLACE_WITH_DB_PASSWORD_FROM_ENV';
ALTER USER 'bhet_app'@'localhost' IDENTIFIED BY 'REPLACE_WITH_DB_PASSWORD_FROM_ENV';
ALTER USER 'bhet_app'@'127.0.0.1' IDENTIFIED BY 'REPLACE_WITH_DB_PASSWORD_FROM_ENV';

GRANT ALL PRIVILEGES ON bhet.* TO 'bhet_app'@'localhost';
GRANT ALL PRIVILEGES ON bhet_test.* TO 'bhet_app'@'localhost';
GRANT ALL PRIVILEGES ON bhet.* TO 'bhet_app'@'127.0.0.1';
GRANT ALL PRIVILEGES ON bhet_test.* TO 'bhet_app'@'127.0.0.1';

FLUSH PRIVILEGES;
