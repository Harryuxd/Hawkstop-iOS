CREATE TABLE IF NOT EXISTS saves (
  event_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  saved_at INTEGER NOT NULL,
  PRIMARY KEY (event_id, device_id)
) WITHOUT ROWID;
