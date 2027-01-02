-- Posts for Vela's own accounts: written here, approved by the maintainer,
-- and sent at the time they chose.
CREATE TABLE posts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  campaign TEXT NOT NULL DEFAULT '',
  notes TEXT NOT NULL DEFAULT '',
  created INTEGER NOT NULL
);

-- What a post says on one network. An empty text means it isn't posted there.
CREATE TABLE versions (
  post INTEGER NOT NULL REFERENCES posts (id),
  network TEXT NOT NULL,
  text TEXT NOT NULL DEFAULT '',
  -- Goes up with every change, so nobody saves over a change they haven't seen.
  rev INTEGER NOT NULL DEFAULT 1,
  editor TEXT NOT NULL DEFAULT 'you',
  edited INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT 'draft' CHECK (state IN ('draft', 'approved', 'sending', 'posted', 'failed', 'unsure')),
  -- Exactly what was approved: the text and the pictures. Anything else isn't sent.
  approved TEXT NOT NULL DEFAULT '',
  due INTEGER NOT NULL DEFAULT 0,
  claimed INTEGER NOT NULL DEFAULT 0,
  posted INTEGER NOT NULL DEFAULT 0,
  remote TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL DEFAULT '',
  problem TEXT NOT NULL DEFAULT '',
  PRIMARY KEY (post, network)
);
CREATE INDEX versions_due ON versions (state, due);

CREATE TABLE history (
  id INTEGER PRIMARY KEY,
  post INTEGER NOT NULL,
  network TEXT NOT NULL,
  text TEXT NOT NULL,
  editor TEXT NOT NULL,
  edited INTEGER NOT NULL
);
CREATE TRIGGER versions_history AFTER UPDATE OF text ON versions WHEN OLD.text != NEW.text AND OLD.text != ''
BEGIN
  INSERT INTO history (post, network, text, editor, edited) VALUES (OLD.post, OLD.network, OLD.text, OLD.editor, OLD.edited);
END;
-- However a text is changed, its approval is gone.
CREATE TRIGGER versions_unapprove AFTER UPDATE OF text ON versions WHEN OLD.text != NEW.text AND NEW.state = 'approved'
BEGIN
  UPDATE versions SET state = 'draft', approved = '', due = 0 WHERE post = NEW.post AND network = NEW.network;
END;

-- The files themselves are in the PICTURES store, under the same id.
CREATE TABLE pictures (
  id TEXT PRIMARY KEY,
  post INTEGER NOT NULL REFERENCES posts (id),
  type TEXT NOT NULL,
  alt TEXT NOT NULL DEFAULT '',
  added INTEGER NOT NULL
);

-- The X sign-in (encrypted), and who each network says we are.
CREATE TABLE accounts (
  network TEXT PRIMARY KEY,
  handle TEXT NOT NULL DEFAULT '',
  tokens TEXT NOT NULL DEFAULT '',
  expires INTEGER NOT NULL DEFAULT 0,
  lease INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT '',
  verifier TEXT NOT NULL DEFAULT '',
  started INTEGER NOT NULL DEFAULT 0,
  problem TEXT NOT NULL DEFAULT ''
);
INSERT INTO accounts (network) VALUES ('x'), ('mastodon');
