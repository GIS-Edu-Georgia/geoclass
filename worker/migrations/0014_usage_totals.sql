-- The owner's long-term usage statistics (src/stats.ts): when a session is deleted (the nightly 6-month cleanup, or
-- by its teacher), its counts are added here first. One row per day the session was made (UTC), teacher and game.
-- Only counts: no session, student, nickname or answer is kept. teacher is the teacher's id, '' for the owner; the
-- name stays in teachers and goes with that record. Only a new table: nothing is rebuilt.
CREATE TABLE usage_totals (
  day       TEXT NOT NULL,              -- YYYY-MM-DD
  teacher   TEXT NOT NULL DEFAULT '',
  game      TEXT NOT NULL,
  sessions  INTEGER NOT NULL DEFAULT 0,
  students  INTEGER NOT NULL DEFAULT 0, -- counted per session: one child in two sessions counts twice
  answers   INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (day, teacher, game)
);

-- The sessions already added to usage_totals: a session deleted, restored from a backup and deleted again is counted
-- once, and while it is back it is left out of the live count. Only the random session id.
CREATE TABLE counted_sessions (
  id TEXT PRIMARY KEY
);
