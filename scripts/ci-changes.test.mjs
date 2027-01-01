// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Tests for ci-changes.mjs: node --test scripts/ci-changes.test.mjs
// (CI's "What changed" job runs them before deciding.)

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { jobsFor } from './ci-changes.mjs';

test('a push runs everything', () => {
  assert.deepEqual(jobsFor(null), { app: true, ui: true, site: true });
});

test('docs-only changes run only the website job', () => {
  assert.deepEqual(jobsFor(['website/guide/tiles.md', 'AGENTS.md', 'website/AGENTS.md', 'CONTRIBUTING.md', '.github/pull_request_template.md']), { app: false, ui: false, site: true });
  assert.deepEqual(jobsFor(['README.md', 'ROADMAP.md']), { app: false, ui: false, site: false });
});

test('docs the Swift tests read run the app jobs', () => {
  for (const file of ['RELEASE-NOTES.md', 'CHANGELOG.md', 'docs/THEMES.md', 'website/terms.md', 'website/reference/media-sites.md']) {
    assert.equal(jobsFor([file]).app, true, file);
  }
});

test('the release notes run the website job too, as the changelog page shows them', () => {
  assert.deepEqual(jobsFor(['RELEASE-NOTES.md']), { app: true, ui: false, site: true });
  assert.deepEqual(jobsFor(['CHANGELOG.md']), { app: true, ui: false, site: true });
});

test('core code runs the app jobs but not the iOS audit', () => {
  assert.deepEqual(jobsFor(['Packages/VelaKit/Sources/VelaCore/NetworkSession.swift']), { app: true, ui: false, site: true });
  assert.deepEqual(jobsFor(['Packages/VelaKit/Tests/VelaCoreTests/QuietRejoinTests.swift']), { app: true, ui: false, site: false });
});

test('screen code, themes, the iOS app, the project, the workflows and their actions run the iOS audit', () => {
  for (const file of [
    'Packages/VelaKit/Sources/VelaUI/Input/InputBar.swift',
    'Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/vela-night.json',
    'Packages/VelaKit/Package.swift',
    'Vela-iOS/VelaApp.swift',
    'Vela-iOSUITests/LargeTextTests.swift',
    'Vela.xcodeproj/project.pbxproj',
    'Config/Vela.xcconfig',
    '.github/workflows/ci.yml',
    '.github/actions/mac-runner/action.yml',
  ]) {
    assert.deepEqual(jobsFor([file]), { app: true, ui: true, site: jobsFor([file]).site }, file);
  }
});

test('the short links run only the website job', () => {
  assert.deepEqual(jobsFor(['links/src/index.ts', 'links/README.md']), { app: false, ui: false, site: true });
});

test('the files the Swift tests read are all kept out of docs-only', () => {
  // Any repository file a test opens by path must not be skippable: list
  // the paths the tests name and check each one runs the app jobs.
  const root = fileURLToPath(new URL('..', import.meta.url));
  const tests = join(root, 'Packages/VelaKit/Tests');
  const named = new Set();
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const path = join(dir, entry.name);
      if (entry.isDirectory()) walk(path);
      else if (entry.name.endsWith('.swift')) {
        for (const match of readFileSync(path, 'utf8').matchAll(/appending(?:Path)?(?:Component)?\((?:path: )?"([^"]+\.(?:md|json|sdef|plist|swift|alfredworkflow))"/g)) {
          named.add(match[1]);
        }
      }
    }
  };
  walk(tests);
  // The ones this check exists for: if these stop being found, the
  // pattern above has gone stale.
  for (const file of ['RELEASE-NOTES.md', 'CHANGELOG.md', 'docs/THEMES.md', 'website/terms.md']) assert.ok(named.has(file), `no test names ${file} any more`);
  for (const file of named) {
    if (file.endsWith('.md') || file.startsWith('website/') || file.startsWith('docs/')) {
      // README.md is only checked for not being an Alfred workflow.
      if (file === 'README.md') continue;
      assert.equal(jobsFor([file]).app, true, `${file} is read by a Swift test but would skip the app jobs`);
    }
  }
});
