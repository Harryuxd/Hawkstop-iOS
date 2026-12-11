-- One posting code per organization; only its SHA-256 hash is stored. Issued by scripts/issue-organizer-code.mjs.
CREATE TABLE IF NOT EXISTS organizer_access (
  organizer_id TEXT PRIMARY KEY,
  code_hash TEXT NOT NULL,
  updated_at INTEGER NOT NULL
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS organizer_posts (
  id TEXT PRIMARY KEY,
  organizer_id TEXT NOT NULL,
  starts_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted INTEGER NOT NULL DEFAULT 0,
  body TEXT NOT NULL
) WITHOUT ROWID;

CREATE INDEX IF NOT EXISTS organizer_posts_starts ON organizer_posts (deleted, starts_at);
