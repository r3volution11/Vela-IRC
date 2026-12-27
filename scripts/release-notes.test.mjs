// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Tests for lib/release-notes.zsh, the sections the release scripts take
// their notes from, on sample files: node --test scripts/release-notes.test.mjs
// (on a Mac, or anywhere with zsh; without it they're skipped).

import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const noZsh = spawnSync('zsh', ['-c', 'true']).status !== 0 && 'needs zsh';
const fixtures = mkdtempSync(join(tmpdir(), 'vela-release-notes-'));
after(() => rmSync(fixtures, { recursive: true, force: true }));

let fixtureCount = 0;
/** A release notes file with these lines. */
function fixture(...lines) {
  const file = join(fixtures, `notes-${++fixtureCount}.md`);
  writeFileSync(file, ['# What\'s New in Vela', '', ...lines, ''].join('\n'));
  return file;
}

/** Runs zsh code with lib/release-notes.zsh sourced, as the scripts do. */
function zsh(code, ...args) {
  const run = spawnSync('zsh', ['-c', `set -euo pipefail; source scripts/lib/release-notes.zsh; ${code}`, 'zsh', ...args], { cwd: root, encoding: 'utf8' });
  return { status: run.status, out: run.stdout.replace(/\n+$/, ''), err: run.stderr };
}

/** What a beta of <version> takes from <file>: its heading, notes and how many entries they have. */
function beta(version, file) {
  const heading = zsh('release_notes_upcoming "$1" "$2"', version, file);
  const notes = zsh('release_notes_upcoming_section "$1" "$2"', version, file);
  const entries = zsh('release_notes_upcoming_section "$1" "$2" | release_notes_entry_count', version, file);
  assert.equal(notes.status, 0, notes.err);
  assert.equal(entries.status, 0, entries.err);
  return { found: heading.status === 0, heading: heading.out, notes: notes.out, entries: Number(entries.out) };
}

const twoSix = ['## 2.6 - 2026-12-24', '', '- **Custom message formats.** Pick one.'];

test('a beta finds its notes under "## <version> - Unreleased"', { skip: noZsh }, () => {
  const file = fixture('## 2.7 - Unreleased', '', '- **Layouts fit the window.** One sentence.', '', '**Fixes:** and more.', '', ...twoSix);
  assert.deepEqual(beta('2.7', file), {
    found: true,
    heading: '2.7 - Unreleased',
    notes: '- **Layouts fit the window.** One sentence.\n\n**Fixes:** and more.',
    entries: 2,
  });
});

test('a beta finds its notes under "## Unreleased"', { skip: noZsh }, () => {
  const file = fixture('## Unreleased', '', '- **Nick width.** One sentence.', '', ...twoSix);
  assert.deepEqual(beta('2.7', file), { found: true, heading: 'Unreleased', notes: '- **Nick width.** One sentence.', entries: 1 });
});

test('brackets and the case of "Unreleased" don\'t matter', { skip: noZsh }, () => {
  assert.equal(beta('2.7', fixture('## [2.7] - unreleased', '', '- One.', '', ...twoSix)).heading, '[2.7] - unreleased');
  assert.equal(beta('2.7', fixture('## [Unreleased]', '', '- One.', '', ...twoSix)).heading, '[Unreleased]');
  assert.equal(beta('2.7', fixture('## 2.7 - Unreleased  ', '', '- One.', '', ...twoSix)).entries, 1);
});

test('the version\'s own section wins over "## Unreleased"', { skip: noZsh }, () => {
  const file = fixture('## Unreleased', '', '## 2.7 - Unreleased', '', '- **Columns fits small screens.** One sentence.', '', ...twoSix);
  assert.deepEqual(beta('2.7', file), { found: true, heading: '2.7 - Unreleased', notes: '- **Columns fits small screens.** One sentence.', entries: 1 });
});

test('a missing section is missing', { skip: noZsh }, () => {
  // Only dated releases.
  assert.deepEqual(beta('2.7', fixture(...twoSix)), { found: false, heading: '', notes: '', entries: 0 });
  // Already dated: that's for the stable release, not a beta.
  assert.deepEqual(beta('2.7', fixture('## 2.7 - 2026-12-30', '', '- One.', '', ...twoSix)), { found: false, heading: '', notes: '', entries: 0 });
  // Another version's section under way.
  assert.deepEqual(beta('2.8', fixture('## 2.7 - Unreleased', '', '- One.', '', ...twoSix)), { found: false, heading: '', notes: '', entries: 0 });
  // No file at all.
  assert.deepEqual(beta('2.7', join(fixtures, 'nothing-here.md')), { found: false, heading: '', notes: '', entries: 0 });
});

test('an empty section is found, with no entries', { skip: noZsh }, () => {
  for (const heading of ['## 2.7 - Unreleased', '## Unreleased']) {
    const file = fixture(heading, '', '### Added', '', '<!-- Nothing yet. -->', '', ...twoSix);
    const found = beta('2.7', file);
    assert.equal(found.found, true, heading);
    assert.equal(found.entries, 0, heading);
    assert.notEqual(zsh('release_notes_upcoming_section "$1" "$2" | release_notes_has_entries', '2.7', file).status, 0, heading);
  }
  assert.deepEqual(beta('2.7', fixture('## 2.7 - Unreleased')), { found: true, heading: '2.7 - Unreleased', notes: '', entries: 0 });
});

test('a stable release and TestFlight still read the version\'s section, dated or not', { skip: noZsh }, () => {
  const section = (version, file) => zsh('release_notes_section "$1" "$2"', version, file).out;
  assert.equal(section('2.7', fixture('## 2.7 - 2026-12-30', '', '- Dated.', '', ...twoSix)), '- Dated.');
  assert.equal(section('2.7', fixture('## 2.7 - Unreleased', '', '- Under way.', '', ...twoSix)), '- Under way.');
  assert.equal(section('2.6', fixture('## 2.7 - Unreleased', '', '- Under way.', '', ...twoSix)), '- **Custom message formats.** Pick one.');
  assert.equal(section('Unreleased', fixture('## Unreleased', '', '- Plain.', '', ...twoSix)), '- Plain.');
  assert.equal(section('2.7', fixture(...twoSix)), '');
});
