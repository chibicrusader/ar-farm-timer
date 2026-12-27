-- 0003: per-event Repeating vs One-time mode.
-- Existing rows default to '[]' (every selected event stays Repeating).
-- Stored value is a JSON object mapping one-time event id -> target occurrence UTC ms.
ALTER TABLE event_prefs ADD COLUMN one_time TEXT NOT NULL DEFAULT '[]';
