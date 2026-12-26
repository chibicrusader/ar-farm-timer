-- 0002: optional In-Game Events & World Bosses alert preferences + dedupe log.
-- Event alerts are never stored in the farm `alerts` table so /sync on farm
-- timers can never interfere with event alerts (and vice versa).
CREATE TABLE IF NOT EXISTS event_prefs (
  sub_id     TEXT PRIMARY KEY,
  enabled    INTEGER NOT NULL DEFAULT 0,
  server     TEXT NOT NULL DEFAULT 'na',
  events     TEXT NOT NULL DEFAULT '[]',
  leads      TEXT NOT NULL DEFAULT '[15]',
  updated_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS event_prefs_enabled ON event_prefs (enabled);

CREATE TABLE IF NOT EXISTS event_sent (
  sub_id         TEXT NOT NULL,
  event_id       TEXT NOT NULL,
  occurrence_utc INTEGER NOT NULL,
  lead           INTEGER NOT NULL,
  sent_at        INTEGER NOT NULL,
  PRIMARY KEY (sub_id, event_id, occurrence_utc, lead)
);

CREATE INDEX IF NOT EXISTS event_sent_sent_at ON event_sent (sent_at);
