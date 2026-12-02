-- 006_activities_booking.sql (UI redesign, STEP 7)
-- Activities you can book (curated group events at public venues), with
-- payment through eSewa ePay v2 or the BHET wallet, plus "when I'm free".
--
-- Sessions are not stored: each activity has a weekly schedule (Nepal time),
-- and the API lists the sessions of the next 28 days. A booking stores the
-- chosen session's start (UTC). Money is in whole Nepali rupees.

-- Public venues get coordinates for the map on the "Place" step. These are
-- places, never anyone's location.
ALTER TABLE venues
  ADD COLUMN latitude  DECIMAL(9,6) NULL AFTER public_note,
  ADD COLUMN longitude DECIMAL(9,6) NULL AFTER latitude;

CREATE TABLE activities (
  id                BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
  title             VARCHAR(80)       NOT NULL,
  summary           VARCHAR(160)      NOT NULL,
  description       VARCHAR(1500)     NOT NULL,
  category          ENUM('OUTDOORS','FOOD','GAMES','CULTURE','SPORTS') NOT NULL,
  host_name         VARCHAR(60)       NOT NULL,
  venue_id          BIGINT UNSIGNED   NOT NULL,
  price_npr         INT UNSIGNED      NOT NULL DEFAULT 0,
  capacity          SMALLINT UNSIGNED NOT NULL,
  duration_minutes  SMALLINT UNSIGNED NOT NULL,
  image_key         VARCHAR(40)       NULL,
  is_active         TINYINT(1)        NOT NULL DEFAULT 1,
  created_at        DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at        DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_activities_title (title),
  CONSTRAINT fk_activities_venue FOREIGN KEY (venue_id) REFERENCES venues (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- weekday: 1 = Monday ... 7 = Sunday; start_time in Nepal time.
CREATE TABLE activity_schedules (
  id           BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  activity_id  BIGINT UNSIGNED  NOT NULL,
  weekday      TINYINT UNSIGNED NOT NULL,
  start_time   TIME             NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_activity_schedules (activity_id, weekday, start_time),
  CONSTRAINT fk_activity_schedules_activity FOREIGN KEY (activity_id) REFERENCES activities (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- PENDING_PAYMENT holds a place until hold_expires_at (an eSewa payment in
-- progress); after that it no longer counts against the capacity.
CREATE TABLE bookings (
  id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  reference        VARCHAR(12)     NOT NULL,
  user_id          BIGINT UNSIGNED NOT NULL,
  activity_id      BIGINT UNSIGNED NOT NULL,
  starts_at        DATETIME(3)     NOT NULL,
  status           ENUM('PENDING_PAYMENT','CONFIRMED','CANCELLED') NOT NULL,
  attendee_name    VARCHAR(60)     NOT NULL,
  contact_phone    VARCHAR(20)     NULL,
  notes            VARCHAR(300)    NULL,
  amount_npr       INT UNSIGNED    NOT NULL,
  hold_expires_at  DATETIME(3)     NULL,
  confirmed_at     DATETIME(3)     NULL,
  cancelled_at     DATETIME(3)     NULL,
  created_at       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_bookings_reference (reference),
  KEY idx_bookings_session (activity_id, starts_at, status),
  KEY idx_bookings_user (user_id, starts_at),
  CONSTRAINT fk_bookings_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_bookings_activity FOREIGN KEY (activity_id) REFERENCES activities (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- One row per payment attempt. transaction_uuid is what eSewa knows it by.
CREATE TABLE payments (
  id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id           BIGINT UNSIGNED NOT NULL,
  purpose           ENUM('BOOKING','TOP_UP') NOT NULL,
  booking_id        BIGINT UNSIGNED NULL,
  method            ENUM('ESEWA','WALLET') NOT NULL,
  amount_npr        INT UNSIGNED    NOT NULL,
  status            ENUM('PENDING','COMPLETE','FAILED') NOT NULL DEFAULT 'PENDING',
  transaction_uuid  VARCHAR(50)     NOT NULL,
  provider_ref      VARCHAR(60)     NULL,
  completed_at      DATETIME(3)     NULL,
  created_at        DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at        DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_payments_uuid (transaction_uuid),
  KEY idx_payments_user (user_id, created_at),
  CONSTRAINT fk_payments_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_payments_booking FOREIGN KEY (booking_id) REFERENCES bookings (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- The wallet is a ledger: the balance is the sum of amount_npr (signed).
CREATE TABLE wallet_transactions (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id      BIGINT UNSIGNED NOT NULL,
  type         ENUM('TOP_UP','PAYMENT','REFUND') NOT NULL,
  amount_npr   INT             NOT NULL,
  description  VARCHAR(120)    NOT NULL,
  booking_id   BIGINT UNSIGNED NULL,
  payment_id   BIGINT UNSIGNED NULL,
  created_at   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  KEY idx_wallet_user (user_id, id),
  CONSTRAINT fk_wallet_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_wallet_booking FOREIGN KEY (booking_id) REFERENCES bookings (id) ON DELETE SET NULL,
  CONSTRAINT fk_wallet_payment FOREIGN KEY (payment_id) REFERENCES payments (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- "When I'm free": days (Nepal time) and parts of the day.
CREATE TABLE user_availability (
  user_id  BIGINT UNSIGNED NOT NULL,
  day      DATE            NOT NULL,
  part     ENUM('MORNING','AFTERNOON','EVENING') NOT NULL,
  PRIMARY KEY (user_id, day, part),
  CONSTRAINT fk_availability_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
