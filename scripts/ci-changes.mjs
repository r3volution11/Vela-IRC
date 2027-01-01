#!/usr/bin/env node
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Which of CI's jobs a pull request needs, from the files it changes.
//
//   node scripts/ci-changes.mjs                 # in CI: BASE and HEAD from the environment
//   node scripts/ci-changes.mjs --files a b c   # try it on a list of paths
//   node scripts/ci-changes.mjs --help
//
// Prints `app=true|false`, `ui=true|false` and `site=true|false`, one per
// line, for $GITHUB_OUTPUT, and a line on what runs to stderr:
//
//   app   Build & test, iOS core and the Mac accessibility audit: anything
//         but docs the tests never read.
//   ui    The iOS accessibility audit (about an hour on GitHub's runner):
//         screen code, themes, the iOS app and its UI tests, the project,
//         the package manifest, build settings, and the workflows and their
//         actions.
//   site  The website job (npm test, docs:build, docs:check, and the short
//         links' tests): the website, links/, RELEASE-NOTES.md (the
//         changelog page), CHANGELOG.md, docs/, and the Swift sources the
//         site's generated reference pages read.
//
// With no BASE (a push to main, next or vela-2, or a manual run) all three
// are true: pushes run everything, so what a pull request skipped is
// still caught on the branch it merges into.
//
// Environment: BASE and HEAD, the pull request's base and head commits.
// The changed files are `git diff --name-only BASE...HEAD`, from where the
// pull request branched. Exit codes: 0, or 2 for an unknown option.

import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

/** Docs no test reads: changing only these skips the app's jobs. */
export function isDocsOnly(file) {
  // Read by Swift tests: the release notes What's New shows and the
  // changelog they're checked against, the theme token table, the terms
  // the app shows, the media sites page.
  const readByTests = ['RELEASE-NOTES.md', 'CHANGELOG.md', 'docs/THEMES.md', 'website/terms.md', 'website/reference/media-sites.md'];
  if (readByTests.includes(file)) return false;
  if (file.startsWith('Packages/')) return false;
  if (file.startsWith('website/') || file.startsWith('links/')) return true;
  if (file.startsWith('.github/ISSUE_TEMPLATE/') || file === '.github/pull_request_template.md') return true;
  if (file.startsWith('.github/')) return false;
  return file.endsWith('.md');
}

/** What the iOS accessibility audit looks at, or what builds and runs it. */
export function touchesUI(file) {
  const prefixes = [
    'Packages/VelaKit/Sources/VelaUI/',
    'Packages/VelaKit/Sources/VelaTheme/',
    'Packages/VelaKit/Package.swift',
    'Packages/VelaKit/Package.resolved',
    'Vela-iOS/',
    'Vela-iOSUITests/',
    'Vela.xcodeproj/',
    'Config/',
    '.github/workflows/',
    '.github/actions/',
    'scripts/ci-changes.mjs',
  ];
  return prefixes.some((prefix) => file.startsWith(prefix));
}

/** What velairc.app is built from, and its short links. */
export function touchesSite(file) {
  return file.startsWith('website/') || file.startsWith('links/') || file === 'RELEASE-NOTES.md' || file === 'CHANGELOG.md' || file.startsWith('docs/')
    || file.startsWith('Packages/VelaKit/Sources/') || file.startsWith('.github/workflows/')
    || file.startsWith('.github/actions/') || file === 'scripts/ci-changes.mjs';
}

/** The jobs `files` need; everything when `files` is null (not a pull request). */
export function jobsFor(files) {
  if (files === null) return { app: true, ui: true, site: true };
  return {
    app: files.some((file) => !isDocsOnly(file)),
    ui: files.some(touchesUI),
    site: files.some(touchesSite),
  };
}

function main(args) {
  if (args.includes('-h') || args.includes('--help')) {
    const source = execFileSync('sed', ['-n', '/^\\/\\/ Which/,/^$/p', fileURLToPath(import.meta.url)], { encoding: 'utf8' });
    process.stdout.write(source.replace(/^\/\/ ?/gm, ''));
    return;
  }
  let files = null;
  if (args[0] === '--files') {
    files = args.slice(1);
  } else if (args.length > 0) {
    process.stderr.write(`ci-changes: unknown option ${args[0]} (see --help)\n`);
    process.exit(2);
  } else if (process.env.BASE) {
    const out = execFileSync('git', ['diff', '--name-only', `${process.env.BASE}...${process.env.HEAD || 'HEAD'}`], { encoding: 'utf8' });
    files = out.split('\n').filter(Boolean);
  }
  const jobs = jobsFor(files);
  for (const [name, value] of Object.entries(jobs)) process.stdout.write(`${name}=${value}\n`);
  const runs = [jobs.app && 'the app jobs', jobs.ui && 'the iOS accessibility audit', jobs.site && 'the website job'].filter(Boolean);
  const scope = files === null ? 'not a pull request' : `${files.length} changed file${files.length === 1 ? '' : 's'}`;
  process.stderr.write(`ci-changes: ${scope}; runs ${runs.join(', ') || 'nothing but this'}\n`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main(process.argv.slice(2));
