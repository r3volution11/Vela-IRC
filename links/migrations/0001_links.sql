-- One row per short link, and its clicks as a total per day (UTC). Nothing
-- about who clicked is ever stored: no address, browser, country or time.
CREATE TABLE links (
  slug TEXT PRIMARY KEY,
  destination TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT '',
  campaign TEXT NOT NULL DEFAULT '',
  created TEXT NOT NULL,
  enabled INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE clicks (
  slug TEXT NOT NULL REFERENCES links (slug),
  day TEXT NOT NULL,
  people INTEGER NOT NULL DEFAULT 0,
  bots INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (slug, day)
) WITHOUT ROWID;
