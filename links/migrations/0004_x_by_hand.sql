-- X charges for posting through its API, so those posts are made by hand and
-- there's no X sign-in to keep.
DROP TABLE accounts;
CREATE TABLE accounts (
  network TEXT PRIMARY KEY,
  handle TEXT NOT NULL DEFAULT '',
  problem TEXT NOT NULL DEFAULT ''
);
INSERT INTO accounts (network) VALUES ('mastodon');
