CREATE TABLE IF NOT EXISTS athletics_posts (
  id TEXT PRIMARY KEY,
  team_id TEXT NOT NULL,
  starts_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted INTEGER NOT NULL DEFAULT 0,
  body TEXT NOT NULL
) WITHOUT ROWID;

CREATE INDEX IF NOT EXISTS athletics_posts_starts ON athletics_posts (deleted, starts_at);
