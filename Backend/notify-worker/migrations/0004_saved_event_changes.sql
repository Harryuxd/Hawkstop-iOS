-- Links a phone's anonymous save ID (the `saves.device_id`) to its push token, so saved-event changes reach it.
CREATE TABLE IF NOT EXISTS push_devices (
  device_id TEXT PRIMARY KEY,
  token TEXT NOT NULL,
  environment TEXT NOT NULL,
  updated_at INTEGER NOT NULL
) WITHOUT ROWID;

CREATE INDEX IF NOT EXISTS push_devices_token ON push_devices (token);

-- The last-seen listing of each event someone with push saved; the cron compares the calendars against it.
CREATE TABLE IF NOT EXISTS watched_events (
  event_id TEXT PRIMARY KEY,
  branch TEXT NOT NULL,
  title TEXT NOT NULL,
  starts_at INTEGER NOT NULL,
  place TEXT NOT NULL DEFAULT '',
  removed INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL
) WITHOUT ROWID;
