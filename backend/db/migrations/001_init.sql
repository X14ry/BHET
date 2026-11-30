-- 001_init.sql
-- Full BHET schema. MySQL 8.0, InnoDB, utf8mb4. All timestamps are UTC.
-- Primary keys: BIGINT UNSIGNED AUTO_INCREMENT everywhere.
-- Deleting a user cascades to all personal data; moderation rows (reports,
-- audit_log) keep history with the user reference set to NULL.

SET NAMES utf8mb4;

-- ---------------------------------------------------------------------------
-- Catalogs
-- ---------------------------------------------------------------------------

-- Area centroids are used ONLY server-side to compute distance bands.
-- They are never a user's exact location and are never sent to other users.
CREATE TABLE areas (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name        VARCHAR(80)     NOT NULL,
  city        VARCHAR(80)     NOT NULL,
  latitude    DECIMAL(9,6)    NOT NULL,
  longitude   DECIMAL(9,6)    NOT NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_areas_name_city (name, city)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE interests (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name        VARCHAR(60)     NOT NULL,
  category    VARCHAR(40)     NOT NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_interests_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE icebreakers (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  text        VARCHAR(255)    NOT NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_icebreakers_text (text)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Display labels for the reports.reason ENUM (served by GET /meta/report-reasons).
CREATE TABLE report_reasons (
  code        VARCHAR(40)       NOT NULL,
  label       VARCHAR(120)      NOT NULL,
  sort_order  TINYINT UNSIGNED  NOT NULL,
  created_at  DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE venues (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name         VARCHAR(120)    NOT NULL,
  area_id      BIGINT UNSIGNED NOT NULL,
  category     ENUM('CAFE','PARK','RESTAURANT','MUSEUM','LIBRARY','MALL','OTHER') NOT NULL,
  public_note  VARCHAR(255)    NULL,
  is_active    TINYINT(1)      NOT NULL DEFAULT 1,
  created_at   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_venues_name_area (name, area_id),
  CONSTRAINT fk_venues_area FOREIGN KEY (area_id) REFERENCES areas (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------------
-- Users and profiles
-- ---------------------------------------------------------------------------

CREATE TABLE users (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  email           VARCHAR(254)    NOT NULL,
  password_hash   VARCHAR(255)    NOT NULL,
  role            ENUM('USER','ADMIN') NOT NULL DEFAULT 'USER',
  status          ENUM('ACTIVE','SUSPENDED','DELETED') NOT NULL DEFAULT 'ACTIVE',
  email_verified  TINYINT(1)      NOT NULL DEFAULT 0,
  date_of_birth   DATE            NOT NULL,
  last_active_at  DATETIME(3)     NULL,
  created_at      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_users_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE profiles (
  user_id           BIGINT UNSIGNED NOT NULL,
  display_name      VARCHAR(50)     NULL,
  gender            VARCHAR(40)     NULL,
  bio               VARCHAR(300)    NULL,
  intention         ENUM('FRIENDS','DATING') NULL,
  area_id           BIGINT UNSIGNED NULL,
  show_area         TINYINT(1)      NOT NULL DEFAULT 1,
  profile_complete  TINYINT(1)      NOT NULL DEFAULT 0,
  created_at        DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at        DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id),
  CONSTRAINT fk_profiles_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_profiles_area FOREIGN KEY (area_id) REFERENCES areas (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE user_interests (
  user_id      BIGINT UNSIGNED NOT NULL,
  interest_id  BIGINT UNSIGNED NOT NULL,
  created_at   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, interest_id),
  CONSTRAINT fk_user_interests_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_user_interests_interest FOREIGN KEY (interest_id) REFERENCES interests (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- storage_key is the driver-specific object key, needed to delete the file.
CREATE TABLE photos (
  id           BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  user_id      BIGINT UNSIGNED  NOT NULL,
  url          VARCHAR(512)     NOT NULL,
  storage_key  VARCHAR(255)     NOT NULL,
  position     TINYINT UNSIGNED NOT NULL,
  created_at   DATETIME(3)      NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_photos_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT chk_photos_position CHECK (position BETWEEN 1 AND 4)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- show_gender: JSON array of gender values to show; NULL means everyone.
-- max_distance_km: NULL means "anywhere".
CREATE TABLE discovery_preferences (
  user_id           BIGINT UNSIGNED   NOT NULL,
  intention_filter  ENUM('FRIENDS','DATING','ANY') NOT NULL DEFAULT 'ANY',
  age_min           TINYINT UNSIGNED  NOT NULL DEFAULT 18,
  age_max           TINYINT UNSIGNED  NOT NULL DEFAULT 99,
  max_distance_km   SMALLINT UNSIGNED NULL,
  show_gender       JSON              NULL,
  created_at        DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at        DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id),
  CONSTRAINT fk_prefs_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT chk_prefs_age CHECK (age_min >= 18 AND age_max >= age_min AND age_max <= 99),
  CONSTRAINT chk_prefs_distance CHECK (max_distance_km IS NULL OR max_distance_km IN (5, 10, 25, 50))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------------
-- Interactions, connections, chat
-- ---------------------------------------------------------------------------

CREATE TABLE interactions (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  from_user_id  BIGINT UNSIGNED NOT NULL,
  to_user_id    BIGINT UNSIGNED NOT NULL,
  type          ENUM('LIKE','PASS','HIDE') NOT NULL,
  created_at    DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at    DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_interactions_pair (from_user_id, to_user_id),
  CONSTRAINT fk_interactions_from FOREIGN KEY (from_user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_interactions_to FOREIGN KEY (to_user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Pairs are stored with user_a_id < user_b_id (enforced in the service layer:
-- MySQL does not allow CHECK constraints on columns used by cascading FKs).
CREATE TABLE connections (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_a_id   BIGINT UNSIGNED NOT NULL,
  user_b_id   BIGINT UNSIGNED NOT NULL,
  intention   ENUM('FRIENDS','DATING') NOT NULL,
  status      ENUM('ACTIVE','UNMATCHED','BLOCKED') NOT NULL DEFAULT 'ACTIVE',
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_connections_pair (user_a_id, user_b_id),
  CONSTRAINT fk_connections_a FOREIGN KEY (user_a_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_connections_b FOREIGN KEY (user_b_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- client_id: optional id generated by the app for optimistic sends, so a
-- retried message is stored only once (see uq_messages_sender_client).
CREATE TABLE messages (
  id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  connection_id  BIGINT UNSIGNED NOT NULL,
  sender_id      BIGINT UNSIGNED NOT NULL,
  body           VARCHAR(1000)   NOT NULL,
  client_id      VARCHAR(64)     NULL,
  read_at        DATETIME(3)     NULL,
  created_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_messages_connection FOREIGN KEY (connection_id) REFERENCES connections (id) ON DELETE CASCADE,
  CONSTRAINT fk_messages_sender FOREIGN KEY (sender_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------------
-- Meetups and trusted contacts
-- ---------------------------------------------------------------------------

-- parent_plan_id links a counter-proposal ("propose change") to the plan it replaces.
-- checkin_sent_at records when the post-meetup safety check-in was sent.
CREATE TABLE meetup_plans (
  id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  connection_id    BIGINT UNSIGNED NOT NULL,
  proposed_by      BIGINT UNSIGNED NOT NULL,
  venue_id         BIGINT UNSIGNED NOT NULL,
  parent_plan_id   BIGINT UNSIGNED NULL,
  scheduled_at     DATETIME(3)     NOT NULL,
  note             VARCHAR(300)    NULL,
  status           ENUM('PROPOSED','ACCEPTED','DECLINED','CANCELLED','COMPLETED') NOT NULL DEFAULT 'PROPOSED',
  responded_at     DATETIME(3)     NULL,
  checkin_sent_at  DATETIME(3)     NULL,
  created_at       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_meetups_connection FOREIGN KEY (connection_id) REFERENCES connections (id) ON DELETE CASCADE,
  CONSTRAINT fk_meetups_proposer FOREIGN KEY (proposed_by) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_meetups_venue FOREIGN KEY (venue_id) REFERENCES venues (id) ON DELETE RESTRICT,
  CONSTRAINT fk_meetups_parent FOREIGN KEY (parent_plan_id) REFERENCES meetup_plans (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Max 3 contacts per user is enforced in the service layer.
CREATE TABLE trusted_contacts (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id     BIGINT UNSIGNED NOT NULL,
  name        VARCHAR(80)     NOT NULL,
  phone       VARCHAR(20)     NULL,
  email       VARCHAR(254)    NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_trusted_contacts_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT chk_trusted_contacts_reachable CHECK (phone IS NOT NULL OR email IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------------
-- Safety and moderation
-- ---------------------------------------------------------------------------

CREATE TABLE blocks (
  blocker_id  BIGINT UNSIGNED NOT NULL,
  blocked_id  BIGINT UNSIGNED NOT NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (blocker_id, blocked_id),
  CONSTRAINT fk_blocks_blocker FOREIGN KEY (blocker_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_blocks_blocked FOREIGN KEY (blocked_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- User references become NULL when an account is deleted, so moderation
-- history survives in anonymised form.
CREATE TABLE reports (
  id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  reporter_id    BIGINT UNSIGNED NULL,
  reported_id    BIGINT UNSIGNED NULL,
  connection_id  BIGINT UNSIGNED NULL,
  reason         ENUM('HARASSMENT','UNSOLICITED_EXPLICIT','FAKE_PROFILE','LOCATION_PRESSURE','UNDERAGE','SCAM_SPAM','OTHER') NOT NULL,
  details        TEXT            NULL,
  status         ENUM('OPEN','REVIEWING','ACTIONED','DISMISSED') NOT NULL DEFAULT 'OPEN',
  reviewed_by    BIGINT UNSIGNED NULL,
  reviewed_at    DATETIME(3)     NULL,
  created_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_reports_reporter FOREIGN KEY (reporter_id) REFERENCES users (id) ON DELETE SET NULL,
  CONSTRAINT fk_reports_reported FOREIGN KEY (reported_id) REFERENCES users (id) ON DELETE SET NULL,
  CONSTRAINT fk_reports_connection FOREIGN KEY (connection_id) REFERENCES connections (id) ON DELETE SET NULL,
  CONSTRAINT fk_reports_reviewer FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE audit_log (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  actor_id    BIGINT UNSIGNED NULL,
  action      VARCHAR(50)     NOT NULL,
  entity      VARCHAR(50)     NOT NULL,
  entity_id   BIGINT UNSIGNED NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_audit_actor FOREIGN KEY (actor_id) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------------
-- Auth support
-- ---------------------------------------------------------------------------

-- token_hash: SHA-256 hex of the opaque refresh token (the raw token is never stored).
CREATE TABLE refresh_tokens (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id     BIGINT UNSIGNED NOT NULL,
  token_hash  CHAR(64)        NOT NULL,
  expires_at  DATETIME(3)     NOT NULL,
  revoked_at  DATETIME(3)     NULL,
  user_agent  VARCHAR(255)    NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_refresh_tokens_hash (token_hash),
  CONSTRAINT fk_refresh_tokens_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- code_hash: SHA-256 hex of the 6-digit code. Codes expire after 10 minutes.
CREATE TABLE otp_codes (
  id           BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  user_id      BIGINT UNSIGNED  NOT NULL,
  purpose      ENUM('VERIFY_EMAIL','RESET_PASSWORD') NOT NULL,
  code_hash    CHAR(64)         NOT NULL,
  expires_at   DATETIME(3)      NOT NULL,
  attempts     TINYINT UNSIGNED NOT NULL DEFAULT 0,
  consumed_at  DATETIME(3)      NULL,
  created_at   DATETIME(3)      NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  CONSTRAINT fk_otp_codes_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE device_tokens (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id     BIGINT UNSIGNED NOT NULL,
  fcm_token   VARCHAR(512)    NOT NULL,
  platform    ENUM('ANDROID','IOS','WEB') NOT NULL,
  created_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_device_tokens_token (fcm_token),
  CONSTRAINT fk_device_tokens_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
