-- 004_identity_verification.sql (UI redesign, STEP 5)
-- Demo identity verification: NOT real ID checking.
--
-- The app has two steps (a selfie and a photo ID). In this demo the user only
-- confirms each step; no image or document is uploaded or stored. Submitting
-- moves the status to PENDING, and a moderator sets VERIFIED or REJECTED with
-- PATCH /admin/users/:id/verification. A rejection clears both steps.
-- One row per user, created on the first step; no row means NOT_STARTED.
CREATE TABLE identity_verifications (
  user_id              BIGINT UNSIGNED NOT NULL,
  status               ENUM('NOT_STARTED','PENDING','VERIFIED','REJECTED') NOT NULL DEFAULT 'NOT_STARTED',
  selfie_done_at       DATETIME(3)     NULL,
  id_document_done_at  DATETIME(3)     NULL,
  submitted_at         DATETIME(3)     NULL,
  reviewed_at          DATETIME(3)     NULL,
  reviewed_by          BIGINT UNSIGNED NULL,
  created_at           DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at           DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id),
  KEY idx_identity_verifications_status (status),
  CONSTRAINT fk_identity_verifications_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_identity_verifications_reviewer FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
