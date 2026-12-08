-- 007_session_management.sql
-- Moderators manage activity sessions: they can cancel a whole session
-- (every place in it is cancelled and paid places are refunded to the
-- wallet) or a single booking, and reopen a cancelled session.

-- A cancelled session stays cancelled (nobody can book it) until reopened.
CREATE TABLE activity_session_cancellations (
  activity_id   BIGINT UNSIGNED NOT NULL,
  starts_at     DATETIME(3)     NOT NULL,
  reason        VARCHAR(200)    NULL,
  cancelled_by  BIGINT UNSIGNED NULL,
  cancelled_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (activity_id, starts_at),
  CONSTRAINT fk_session_cancel_activity FOREIGN KEY (activity_id) REFERENCES activities (id) ON DELETE CASCADE,
  CONSTRAINT fk_session_cancel_by FOREIGN KEY (cancelled_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Who cancelled a booking, and why (shown to the person who booked).
ALTER TABLE bookings
  ADD COLUMN cancelled_by_admin TINYINT(1)   NOT NULL DEFAULT 0 AFTER cancelled_at,
  ADD COLUMN cancel_reason      VARCHAR(200) NULL AFTER cancelled_by_admin;

-- "Your booking was cancelled" in the in-app list.
ALTER TABLE notifications
  MODIFY COLUMN type ENUM('CHAT_MESSAGE','NEW_CONNECTION','MEETUP','SAFETY_CHECKIN','BOOKING_CANCELLED') NOT NULL,
  ADD COLUMN booking_id BIGINT UNSIGNED NULL AFTER meetup_status,
  ADD CONSTRAINT fk_notifications_booking FOREIGN KEY (booking_id) REFERENCES bookings (id) ON DELETE CASCADE;
