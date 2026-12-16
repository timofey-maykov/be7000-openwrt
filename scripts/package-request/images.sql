CREATE TABLE IF NOT EXISTS image_jobs (
 id TEXT PRIMARY KEY, created INTEGER NOT NULL, checked INTEGER NOT NULL,
 state TEXT NOT NULL, run INTEGER UNIQUE, artifact INTEGER,
 sha TEXT, filename TEXT, expires INTEGER
);
CREATE INDEX IF NOT EXISTS image_age ON image_jobs(created);
CREATE TABLE IF NOT EXISTS image_selections (
 id TEXT PRIMARY KEY REFERENCES image_jobs(id) ON DELETE CASCADE,
 version TEXT NOT NULL, selection TEXT NOT NULL
);
