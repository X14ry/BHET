-- Runs once, on the first start of an empty Docker volume (after the entrypoint
-- has created the `bhet` database and the `bhet_app` user).
CREATE DATABASE IF NOT EXISTS bhet_test CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
GRANT ALL PRIVILEGES ON bhet_test.* TO 'bhet_app'@'%';
FLUSH PRIVILEGES;
