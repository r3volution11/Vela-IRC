-- What the generator needs to manage links: a name and notes for the
-- maintainer, the kind of place for Google Analytics, and how the last check
-- of the page it leads to went (an HTTP status; 0 with a date is no answer).
ALTER TABLE links ADD COLUMN title TEXT NOT NULL DEFAULT '';
ALTER TABLE links ADD COLUMN notes TEXT NOT NULL DEFAULT '';
ALTER TABLE links ADD COLUMN medium TEXT NOT NULL DEFAULT 'social';
ALTER TABLE links ADD COLUMN checked TEXT NOT NULL DEFAULT '';
ALTER TABLE links ADD COLUMN status INTEGER NOT NULL DEFAULT 0;

-- The part of a day's people who scanned the link's QR code. Still a total.
ALTER TABLE clicks ADD COLUMN scans INTEGER NOT NULL DEFAULT 0;
