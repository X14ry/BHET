-- 005_notifications.sql (UI redesign, STEP 6)
-- The in-app notification list (GET /me/notifications). A row is written for
-- every event BHET would push (new message, new connection, meetup update,
-- safety check-in), whether or not Firebase push is enabled.
--
-- Texts are not stored: they are built when the list is read, from `type`,
-- `meetup_status`, `count` and the actor's current display name.
-- New messages in one chat share one unread row (`count` goes up), so a busy
-- chat does not flood the list; reading the chat marks that row read.
-- Rows of a person's ended connection are hidden by the list query; rows
-- disappear with either account (cascade).
CREATE TABLE notifications (
  id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id        BIGINT UNSIGNED NOT NULL,
  type           ENUM('CHAT_MESSAGE','NEW_CONNECTION','MEETUP','SAFETY_CHECKIN') NOT NULL,
  actor_id       BIGINT UNSIGNED NULL,
  connection_id  BIGINT UNSIGNED NULL,
  meetup_id      BIGINT UNSIGNED NULL,
  meetup_status  VARCHAR(20)     NULL,
  count          INT UNSIGNED    NOT NULL DEFAULT 1,
  read_at        DATETIME(3)     NULL,
  created_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  KEY idx_notifications_user_created (user_id, created_at),
  KEY idx_notifications_unread_chat (user_id, type, connection_id, read_at),
  CONSTRAINT fk_notifications_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_notifications_actor FOREIGN KEY (actor_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_notifications_connection FOREIGN KEY (connection_id) REFERENCES connections (id) ON DELETE CASCADE,
  CONSTRAINT fk_notifications_meetup FOREIGN KEY (meetup_id) REFERENCES meetup_plans (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
