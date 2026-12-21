-- Teachers ask for a key in the app; the owner approves (a key is made and emailed) or refuses (src/key_requests.ts).
-- A request is kept until then, at most 30 days (src/retention.ts). Only adds: no existing row changes.
CREATE TABLE key_requests (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 100),
  email       TEXT NOT NULL UNIQUE CHECK (length(email) BETWEEN 3 AND 254),
  phone       TEXT CHECK (phone IS NULL OR length(phone) BETWEEN 1 AND 30),
  created_at  INTEGER NOT NULL
);

-- A teacher's email address, to send their key and end dates. Empty for teachers made before this; deleted with the
-- teacher (deleteOldTeachers).
ALTER TABLE teachers ADD COLUMN email TEXT CHECK (email IS NULL OR length(email) BETWEEN 3 AND 254);
