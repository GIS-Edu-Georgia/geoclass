-- The owner's statistics (src/stats.ts) and the nightly cleanup (src/retention.ts) pick sessions by when they were
-- made: an index, so they don't read every session to find them. Only an index: no data changes.
CREATE INDEX sessions_created ON sessions (created_at);
