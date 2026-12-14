CREATE TABLE IF NOT EXISTS store_jobs (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, profile TEXT NOT NULL,
  state TEXT NOT NULL DEFAULT 'queued', created INTEGER NOT NULL,
  started INTEGER, changed INTEGER NOT NULL, run INTEGER UNIQUE,
  duration INTEGER, reason TEXT
);
CREATE INDEX IF NOT EXISTS store_pending ON store_jobs(state,created);
