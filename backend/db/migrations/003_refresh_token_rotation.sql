-- 003_refresh_token_rotation.sql (Phase 1)
-- Schema change to section 5: refresh_tokens.rotated_at.
--
-- A refresh token can be revoked for two different reasons:
--   * rotated_at IS NOT NULL: it was exchanged for a new token by POST /auth/refresh.
--     Presenting it again means it was copied, so every session of the user is revoked.
--   * rotated_at IS NULL: it was closed by logout, a password change/reset or a
--     suspension. Presenting it again is simply an invalid session.
ALTER TABLE refresh_tokens
  ADD COLUMN rotated_at DATETIME(3) NULL AFTER revoked_at;
