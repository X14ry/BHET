-- 002_indexes.sql
-- Secondary indexes for the main query paths. Unique keys and primary keys
-- are declared in 001_init.sql. The discovery index plan is explained in
-- docs/API.md ("Index plan").

-- Discovery: candidate filtering
CREATE INDEX idx_users_status_active   ON users (status, last_active_at);
CREATE INDEX idx_users_dob             ON users (date_of_birth);
CREATE INDEX idx_profiles_discovery    ON profiles (profile_complete, intention, area_id);
CREATE INDEX idx_user_interests_rev    ON user_interests (interest_id, user_id);
CREATE INDEX idx_interactions_to_type  ON interactions (to_user_id, type, from_user_id);
CREATE INDEX idx_blocks_blocked        ON blocks (blocked_id, blocker_id);

-- Profile photos in display order
CREATE INDEX idx_photos_user_position  ON photos (user_id, position);

-- Connections list for either side of the pair
CREATE INDEX idx_connections_a_status  ON connections (user_a_id, status);
CREATE INDEX idx_connections_b_status  ON connections (user_b_id, status);

-- Chat: newest-first pagination, unread counts, idempotent optimistic sends
CREATE INDEX idx_messages_connection_id    ON messages (connection_id, id);
CREATE INDEX idx_messages_unread           ON messages (connection_id, sender_id, read_at);
CREATE UNIQUE INDEX uq_messages_sender_client ON messages (sender_id, client_id);

-- Venues by area/category
CREATE INDEX idx_venues_area_category  ON venues (area_id, category, is_active);

-- Meetups per connection and safety check-in scan
CREATE INDEX idx_meetups_connection_time ON meetup_plans (connection_id, scheduled_at);
CREATE INDEX idx_meetups_status_time     ON meetup_plans (status, scheduled_at);

-- Moderation queue and report rate limiting
CREATE INDEX idx_reports_status_created   ON reports (status, created_at);
CREATE INDEX idx_reports_reporter_created ON reports (reporter_id, created_at);

-- Auth lookups
CREATE INDEX idx_refresh_tokens_user   ON refresh_tokens (user_id, revoked_at);
CREATE INDEX idx_otp_user_purpose      ON otp_codes (user_id, purpose, created_at);

-- Audit trail
CREATE INDEX idx_audit_entity          ON audit_log (entity, entity_id);
CREATE INDEX idx_audit_actor_created   ON audit_log (actor_id, created_at);
