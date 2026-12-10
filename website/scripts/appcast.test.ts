// Checks the update feed tools (appcast.mjs): release notes, adding items,
// keeping earlier ones, and checking a feed.
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync, spawnSync } from 'node:child_process'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import {
  addItem,
  checkAppcast,
  compareReleases,
  displayVersion,
  emptyAppcast,
  itemProblems,
  itemXML,
  markdownToHTML,
  offeredItem,
  parseDisplayVersion,
  parseItems,
  releaseAssetURL,
  releaseNotesHTML,
  releaseTag,
  wellFormednessProblems,
} from './appcast.mjs'

const here = dirname(fileURLToPath(import.meta.url))
// 64 bytes of base64, like sign_update's output.
const SIGNATURE_A = 'N9EyxoG6KK9yWmOkIG4CtoniRIMwAsxCWwBBu72lLqDaD30hI3St4ctV8JQ99eM4gueD6Z+uWYk7rKzCuoQZCg=='
const SIGNATURE_B = 'WVyVJpOx+a5+vNWJVY79TRjFKveNk+VhGJf2iti4CZtJsJewIUGvh/1AKKEAFbH1qUwx+vro1ECuzOsMmumoBA=='

const NOTES = `### Updates

- **Vela updates itself.** Choose **Vela → Check for Updates…**, or let it check
  once a day. See [Updates](/guide/updates) and the [roadmap](ROADMAP.md).
  - The ban mask stays \`*!*@host\`, and *this* is emphasis.
  - Off with \`updates.checkAutomatically\`.
- Fixed a crash ([details](https://example.com/a?b=1&c=2)).

1. First
2. Second
`

const release = (overrides = {}) => ({
  version: '1.1.0',
  build: '2',
  minimumSystemVersion: '26.0',
  url: releaseAssetURL('1.1.0'),
  length: 23456789,
  signature: SIGNATURE_A,
  notesHTML: releaseNotesHTML(NOTES, { repositoryBase: 'https://github.com/r3volution11/Vela-IRC/blob/v1.1.0/' }),
  date: new Date('2026-12-01T10:00:00Z'),
  ...overrides,
})

const hasXmllint = spawnSync('xmllint', ['--version']).status === 0

test('release notes: headings, nested lists, wrapped lines and inline formatting', () => {
  const html = markdownToHTML(NOTES, { repositoryBase: 'https://github.com/r3volution11/Vela-IRC/blob/v1.1.0/' })
  assert.equal(
    html,
    [
      '<h3>Updates</h3>',
      '<ul><li><strong>Vela updates itself.</strong> Choose <strong>Vela → Check for Updates…</strong>, or let it check once a day. ' +
        'See <a href="https://velairc.app/guide/updates">Updates</a> and the <a href="https://github.com/r3volution11/Vela-IRC/blob/v1.1.0/ROADMAP.md">roadmap</a>.' +
        '<ul><li>The ban mask stays <code>*!*@host</code>, and <em>this</em> is emphasis.</li><li>Off with <code>updates.checkAutomatically</code>.</li></ul></li>' +
        '<li>Fixed a crash (<a href="https://example.com/a?b=1&amp;c=2">details</a>).</li></ul>',
      '<ol><li>First</li><li>Second</li></ol>',
    ].join('\n'),
  )
})

test('release notes escape HTML but keep <kbd>', () => {
  assert.equal(markdownToHTML('Press <kbd>⌘</kbd><kbd>Q</kbd> & <script>x</script>'), '<p>Press <kbd>⌘</kbd><kbd>Q</kbd> &amp; &lt;script&gt;x&lt;/script&gt;</p>')
  assert.match(releaseNotesHTML('- a'), /^<style>[^<]*<\/style>\n<ul><li>a<\/li><\/ul>$/)
})

test('the first item goes into an empty feed', () => {
  const xml = addItem(emptyAppcast(), release())
  assert.deepEqual(checkAppcast(xml), [])
  const [item] = parseItems(xml)
  assert.equal(item.version, '1.1.0')
  assert.equal(item.build, '2')
  assert.equal(item.minimumSystemVersion, '26.0')
  assert.equal(item.signature, SIGNATURE_A)
  assert.equal(item.length, '23456789')
  assert.equal(item.url, 'https://github.com/r3volution11/Vela-IRC/releases/download/v1.1.0/Vela.dmg')
  assert.equal(item.type, 'application/octet-stream')
  assert.equal(item.channel, undefined)
  assert.equal(item.pubDate, 'Tue, 01 Dec 2026 10:00:00 +0000')
  assert.match(xml, /<sparkle:fullReleaseNotesLink>https:\/\/velairc\.app\/changelog<\/sparkle:fullReleaseNotesLink>/)
  assert.match(xml, /<description><!\[CDATA\[<style>/)
})

test('a new release goes first and earlier items are kept as they were', () => {
  const first = addItem(emptyAppcast(), release())
  const firstItem = first.match(/ {4}<item>[\s\S]*?<\/item>/)[0]
  const second = addItem(first, release({ version: '1.2.0', build: '3', url: releaseAssetURL('1.2.0'), length: 24000000, signature: SIGNATURE_B }))
  assert.deepEqual(checkAppcast(second), [])
  assert.deepEqual(parseItems(second).map((item) => item.build), ['3', '2'])
  assert.ok(second.includes(firstItem), 'the 1.1.0 item is unchanged')
  assert.equal(parseItems(second)[0].signature, SIGNATURE_B)
  assert.equal(parseItems(second)[0].length, '24000000')
  // The feed around the items is untouched.
  assert.ok(second.startsWith(emptyAppcast().split('  </channel>')[0]))
})

test('a build or version that is already there is refused', () => {
  const xml = addItem(emptyAppcast(), release())
  assert.throws(() => addItem(xml, release({ version: '1.1.1' })), /already has build 2/)
  assert.throws(() => addItem(xml, release({ build: '3' })), /already has version 1\.1\.0/)
})

// A beta of `version`: its number, build and the enclosure of its tag.
const beta = (version, number, build, overrides = {}) =>
  release({ version, build, channel: 'beta', number, url: releaseAssetURL(version, 'beta', number), ...overrides })
const stable = (version, build, overrides = {}) =>
  release({ version, build, url: releaseAssetURL(version), ...overrides })
// A feed with these releases, oldest first (as they were released).
const feedOf = (...releases) => releases.reduce((xml, next) => addItem(xml, next), emptyAppcast())
// Items in the given order (newest first), bypassing addItem's own refusals.
const feedInOrder = (...releases) =>
  emptyAppcast().replace('  </channel>', `${releases.map((next) => itemXML(next)).join('\n')}\n  </channel>`)

test('versions, tags and enclosures of stable releases and betas', () => {
  assert.equal(displayVersion('1.6.1'), '1.6.1')
  assert.equal(displayVersion('1.7.0', 'beta', 2), '1.7.0 Beta 2')
  assert.equal(releaseTag('1.6.1'), 'v1.6.1')
  assert.equal(releaseTag('1.7.0', 'beta', 2), 'v1.7.0-beta.2')
  assert.equal(releaseAssetURL('1.7.0', 'beta', 2), 'https://github.com/r3volution11/Vela-IRC/releases/download/v1.7.0-beta.2/Vela.dmg')
  assert.deepEqual(parseDisplayVersion('1.7.0 Beta 2'), { version: '1.7.0', channel: 'beta', number: 2 })
  assert.deepEqual(parseDisplayVersion('1.6.1'), { version: '1.6.1' })
  assert.deepEqual(parseDisplayVersion('2.0'), { version: '2.0' })
  assert.deepEqual(parseDisplayVersion('2.0 Beta 1'), { version: '2.0', channel: 'beta', number: 1 })
  assert.equal(releaseTag('2.0'), 'v2.0')
  for (const bad of ['1.7.0 Alpha 1', '1.7.0 Beta', '1.7.0 Beta 0', '1.7.0-beta.2', '2', '1.7.0.1', '2.0.', '']) assert.equal(parseDisplayVersion(bad), null, bad)
  assert.throws(() => displayVersion('1.7.0', 'alpha', 1), /unknown channel alpha/)
  assert.throws(() => releaseTag('1.7.0', 'beta'), /needs its number/)
})

test('releases order by version, then stage: betas before their stable release', () => {
  const order = ['1.6.1', '1.7.0 Beta 1', '1.7.0 Beta 2', '1.7.0 Beta 10', '1.7.0', '1.7.1 Beta 1', '1.10.0', '2.0 Beta 1', '2.0', '2.0.1 Beta 1', '2.0.1', '2.1']
  const releases = order.map((text) => parseDisplayVersion(text))
  for (let i = 0; i < releases.length; i++) {
    for (let j = 0; j < releases.length; j++) {
      assert.equal(Math.sign(compareReleases(releases[i], releases[j])), Math.sign(i - j), `${order[i]} vs ${order[j]}`)
    }
  }
})

test('a beta is in the beta channel, with its label in the title and version', () => {
  const xml = feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '7'))
  assert.deepEqual(checkAppcast(xml), [])
  const [item] = parseItems(xml)
  assert.equal(item.channel, 'beta')
  assert.equal(item.version, '1.7.0 Beta 1')
  assert.equal(item.title, 'Vela 1.7.0 Beta 1')
  assert.equal(item.url, 'https://github.com/r3volution11/Vela-IRC/releases/download/v1.7.0-beta.1/Vela.dmg')
  assert.deepEqual(parseItems(xml).map((each) => each.channel), ['beta', undefined])
  assert.match(xml, /<sparkle:channel>beta<\/sparkle:channel>/)
})

test('a beta out of its channel, or a stable release in one, is a problem', () => {
  const problems = (xml) => checkAppcast(xml).join('\n')
  const good = feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '7'))
  // Without <sparkle:channel>, every stable user would be offered the beta.
  assert.match(problems(good.replace('      <sparkle:channel>beta</sparkle:channel>\n', '')), /1\.7\.0 Beta 1 \(7\): a beta must be in the beta channel/)
  assert.match(problems(good.replace('<sparkle:channel>beta</sparkle:channel>', '<sparkle:channel>alpha</sparkle:channel>')), /isn't a channel Vela's updater knows/)
  const stableInBeta = feedOf(stable('1.6.1', '6')).replace('</sparkle:shortVersionString>', '</sparkle:shortVersionString>\n      <sparkle:channel>beta</sparkle:channel>')
  assert.match(problems(stableInBeta), /1\.6\.1 \(6\): it's in the beta channel, so its version must say which beta/)
  assert.match(problems(good.replace('<title>Vela 1.7.0 Beta 1</title>', '<title>Vela 1.7.0</title>')), /<title> must be "Vela 1\.7\.0 Beta 1"/)
  assert.match(problems(good.replace('/v1.7.0-beta.1/', '/v1.7.0/')), /enclosure must be .*v1\.7\.0-beta\.1\/Vela\.dmg/)
  assert.match(problems(good.replace(/1\.7\.0 Beta 1/g, '1.7.0 Alpha 1')), /shortVersionString> must be/)
})

test('build numbers rise across channels, and never repeat', () => {
  const xml = feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '7'))
  assert.throws(() => addItem(xml, beta('1.7.0', 2, '6')), /already has build 6/)
  assert.throws(() => addItem(xml, stable('1.6.2', '7')), /already has build 7/)
  assert.throws(() => addItem(xml, beta('1.7.0', 1, '8')), /already has version 1\.7\.0 Beta 1/)
  // A lower build than the newest item, in another channel, is still out of order.
  const lower = addItem(feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '8')), stable('1.6.2', '7'))
  assert.match(checkAppcast(lower).join('\n'), /1\.7\.0 Beta 1 \(8\): items must be newest first, across channels: its build is higher than 1\.6\.2 \(7\), the item above it/)
})

test('a stable release goes after its betas, never before one', () => {
  // 1.7.0 Beta 1 (7), Beta 2 (8), then 1.7.0 (9): right.
  assert.deepEqual(checkAppcast(feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '7'), beta('1.7.0', 2, '8'), stable('1.7.0', '9'))), [])
  // A beta of 1.7.0 after 1.7.0 itself: wrong, whatever the order in the file.
  const late = feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '7'), stable('1.7.0', '8'), beta('1.7.0', 2, '9'))
  assert.match(checkAppcast(late).join('\n'), /1\.7\.0 Beta 2 \(9\): it has a higher build than 1\.7\.0 \(8\), which is already out: a beta goes before its version's stable release/)
  const swapped = feedInOrder(stable('1.7.0', '9'), beta('1.7.0', 2, '10'))
  assert.ok(checkAppcast(swapped).some((problem) => /newest first/.test(problem)))
})

test('nothing after a stable release is older than it', () => {
  // A fix to 1.6 after 1.7.0 shipped: Sparkle would offer 1.6.2 to 1.7.0.
  const older = feedOf(stable('1.6.1', '6'), stable('1.7.0', '7'), stable('1.6.2', '8'))
  assert.match(checkAppcast(older).join('\n'), /1\.6\.2 \(8\): it has a higher build than 1\.7\.0 \(7\) but isn't a newer version/)
  const olderBeta = feedOf(stable('1.7.0', '7'), beta('1.6.5', 1, '8'))
  assert.match(checkAppcast(olderBeta).join('\n'), /1\.6\.5 Beta 1 \(8\): it has a higher build than 1\.7\.0 \(7\) but isn't a newer version/)
})

test('betas go up, and a fix to the stable version may ship while a beta is out', () => {
  const backwards = feedOf(stable('1.6.1', '6'), beta('1.7.0', 2, '7'), beta('1.7.0', 1, '8'))
  assert.match(checkAppcast(backwards).join('\n'), /1\.7\.0 Beta 1 \(8\): it has a higher build than 1\.7\.0 Beta 2 \(7\) but isn't a later beta/)
  const olderLine = feedOf(beta('1.8.0', 1, '7'), beta('1.7.0', 3, '8'))
  assert.match(checkAppcast(olderLine).join('\n'), /1\.7\.0 Beta 3 \(8\): .* isn't a later beta/)
  // 1.6.2 while 1.7.0 Beta 1 is out, then Beta 2, a beta of a newer version, then the final release.
  assert.deepEqual(checkAppcast(feedOf(stable('1.6.1', '6'), beta('1.7.0', 1, '7'), stable('1.6.2', '8'), beta('1.7.0', 2, '9'), beta('1.8.0', 1, '10'), stable('1.7.0', '11'), stable('1.8.0', '12'))), [])
})

test('Sparkle offers stable apps only stable releases, and beta apps the newest of either', () => {
  // Stable 1.6.1 (6), 1.7.0 Beta 1 (7), Beta 2 (8), a fix 1.6.2 (9), then 1.7.0 (10).
  const at = (...releases) => feedOf(stable('1.6.1', '6'), ...releases)
  const offer = (xml, build, channels = [], system = undefined) =>
    offeredItem(xml, { build, channels, system })?.version
  const betaOut = at(beta('1.7.0', 1, '7'), beta('1.7.0', 2, '8'))
  assert.equal(offer(betaOut, '6'), undefined, 'a stable app never sees a beta')
  assert.equal(offer(betaOut, '6', ['beta']), '1.7.0 Beta 2', 'after choosing Beta, the newest beta')
  assert.equal(offer(betaOut, '7', ['beta']), '1.7.0 Beta 2', 'beta to beta')
  assert.equal(offer(betaOut, '8'), undefined, 'back on Stable, a beta app waits for a stable release that passes it')
  const fix = at(beta('1.7.0', 1, '7'), beta('1.7.0', 2, '8'), stable('1.6.2', '9'))
  assert.equal(offer(fix, '6'), '1.6.2')
  const final = at(beta('1.7.0', 1, '7'), beta('1.7.0', 2, '8'), stable('1.6.2', '9'), stable('1.7.0', '10'))
  assert.equal(offer(final, '8'), '1.7.0', 'beta to stable once a stable passes it')
  assert.equal(offer(final, '8', ['beta']), '1.7.0')
  assert.equal(offer(final, '10', ['beta']), undefined)
  const newerMac = at(stable('1.7.0', '7', { minimumSystemVersion: '27.0' }))
  assert.equal(offer(newerMac, '6', [], '26.4'), undefined, 'not on a Mac older than its minimum')
  assert.equal(offer(newerMac, '6', [], '27.0.1'), '1.7.0')
})

test('expecting an item says what differs', () => {
  const xml = feedOf(stable('1.6.1', '6'), beta('1.7.0', 2, '7', { length: 4242 }))
  assert.deepEqual(itemProblems(xml, { build: '7', version: '1.7.0', channel: 'beta', number: 2, length: 4242, signature: SIGNATURE_A }), [])
  assert.deepEqual(itemProblems(xml, { build: '6', version: '1.6.1' }), [])
  assert.deepEqual(itemProblems(xml, { build: '7', version: '1.7.0' }), [
    'build 7 is version 1.7.0 Beta 2, expected 1.7.0',
    'build 7 is in the beta channel, expected no channel (stable)',
    'build 7\'s enclosure is https://github.com/r3volution11/Vela-IRC/releases/download/v1.7.0-beta.2/Vela.dmg, expected https://github.com/r3volution11/Vela-IRC/releases/download/v1.7.0/Vela.dmg',
  ])
  assert.deepEqual(itemProblems(xml, { build: '8', version: '1.7.0' }), ['it has no item for build 8'])
  assert.match(itemProblems(xml, { build: '7', version: '1.7.0', channel: 'beta', number: 2, length: 1 }).join('\n'), /length is 4242, expected 1/)
  assert.match(itemProblems(xml, { build: '7', version: '1.7.0', channel: 'beta', number: 2, signature: SIGNATURE_B }).join('\n'), /signature isn't the one expected/)
})

test('checking finds incomplete items and broken XML', () => {
  const good = addItem(emptyAppcast(), release())
  const problems = (xml, options) => checkAppcast(xml, options).join('\n')
  assert.match(problems(good.replace(SIGNATURE_A, 'abc')), /EdDSA signature/)
  assert.match(problems(good.replace('length="23456789"', 'length="0"')), /length in bytes/)
  assert.match(problems(good.replace('/v1.1.0/Vela.dmg', '/v1.0.0/Vela.dmg')), /enclosure must be/)
  assert.deepEqual(checkAppcast(good.replace(releaseAssetURL('1.1.0'), 'http://localhost:8123/Vela.dmg'), { local: true }), [])
  assert.match(problems(good.replace('<sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>', '')), /minimumSystemVersion/)
  assert.match(problems(good.replace('</title>', '')), /closes|unclosed/)
  assert.match(problems(good.replace('<language>en</language>', '<language>en & more</language>')), /bare &/)
  // Oldest first is wrong: 1.0.1 (1), then 1.1.0 (2).
  const older = addItem(emptyAppcast(), release({ version: '1.0.1', build: '1', url: releaseAssetURL('1.0.1') }))
  const newerItem = good.match(/ {4}<item>[\s\S]*?<\/item>/)[0]
  assert.match(problems(older.replace('  </channel>', `${newerItem}\n  </channel>`)), /newest first/)
  assert.deepEqual(wellFormednessProblems(emptyAppcast()), [])
})

test('the published feed is valid', () => {
  const xml = readFileSync(join(here, '..', 'public', 'appcast.xml'), 'utf8')
  assert.deepEqual(checkAppcast(xml), [])
})

test('the command line adds an item, as scripts/release.sh runs it', () => {
  const dir = mkdtempSync(join(tmpdir(), 'vela-appcast-'))
  try {
    const feed = join(dir, 'appcast.xml')
    const notes = join(dir, 'notes.md')
    writeFileSync(feed, emptyAppcast())
    writeFileSync(notes, NOTES)
    const script = join(here, 'appcast.mjs')
    const add = (version, build, signature) =>
      execFileSync(process.execPath, [script, 'add', feed, '--version', version, '--build', build, '--minimum-system', '26.0',
        '--length', '1234', '--signature', signature, '--notes-file', notes], { encoding: 'utf8' })
    add('1.1.0', '2', SIGNATURE_A)
    add('1.2.0', '3', SIGNATURE_B)
    const xml = readFileSync(feed, 'utf8')
    assert.deepEqual(checkAppcast(xml), [])
    assert.deepEqual(parseItems(xml).map((item) => [item.version, item.signature]), [['1.2.0', SIGNATURE_B], ['1.1.0', SIGNATURE_A]])
    // Relative links point at the files as of the release's tag.
    assert.match(xml, /blob\/v1\.2\.0\/ROADMAP\.md/)
    assert.equal(spawnSync(process.execPath, [script, 'has', feed, '--build', '3']).status, 0)
    assert.equal(spawnSync(process.execPath, [script, 'has', feed, '--build', '4']).status, 1)
    assert.equal(spawnSync(process.execPath, [script, 'check', feed]).status, 0)
    // A second run for the same build fails and leaves the feed alone.
    const again = spawnSync(process.execPath, [script, 'add', feed, '--version', '1.2.0', '--build', '3', '--minimum-system', '26.0',
      '--length', '1', '--signature', SIGNATURE_A, '--notes-file', notes])
    assert.equal(again.status, 2)
    assert.equal(readFileSync(feed, 'utf8'), xml)
    if (hasXmllint) assert.equal(spawnSync('xmllint', ['--noout', feed]).status, 0)
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
})

test('the command line adds a beta, and answers what the release scripts ask', () => {
  const dir = mkdtempSync(join(tmpdir(), 'vela-appcast-'))
  try {
    const feed = join(dir, 'appcast.xml')
    const notes = join(dir, 'notes.md')
    writeFileSync(feed, emptyAppcast())
    writeFileSync(notes, NOTES)
    const script = join(here, 'appcast.mjs')
    const run = (...args) => spawnSync(process.execPath, [script, ...args], { encoding: 'utf8' })
    const add = (version, build, signature, ...more) =>
      run('add', feed, '--version', version, '--build', build, '--minimum-system', '26.0', '--length', '1234', '--signature', signature, '--notes-file', notes, ...more)
    assert.equal(add('1.6.1', '6', SIGNATURE_A).status, 0)
    // What the preflight asks before a beta is built.
    assert.equal(run('can-add', feed, '--version', '1.7.0', '--build', '7', '--channel', 'beta', '--number', '1').status, 0)
    const taken = run('can-add', feed, '--version', '1.7.0', '--build', '6', '--channel', 'beta', '--number', '1')
    assert.equal(taken.status, 1)
    assert.match(taken.stderr, /already has build 6/)
    const added = add('1.7.0', '7', SIGNATURE_B, '--channel', 'beta', '--number', '1')
    assert.equal(added.status, 0, added.stderr)
    assert.match(added.stdout, /added Vela 1\.7\.0 Beta 1 \(7\) to the beta channel/)
    const xml = readFileSync(feed, 'utf8')
    assert.deepEqual(checkAppcast(xml), [])
    const [item] = parseItems(xml)
    assert.equal(item.channel, 'beta')
    assert.equal(item.url, releaseAssetURL('1.7.0', 'beta', 1))
    // Relative links point at the files as of the beta's tag.
    assert.match(xml, /blob\/v1\.7\.0-beta\.1\/ROADMAP\.md/)
    // The stable 1.7.0 may follow; a 1.6.2 with a lower build than the beta may not.
    assert.equal(run('can-add', feed, '--version', '1.7.0', '--build', '8').status, 0)
    const below = run('can-add', feed, '--version', '1.6.2', '--build', '5')
    assert.equal(below.status, 1)
    assert.match(below.stderr, /newest first/)
    // What --publish and verify-release.sh --published ask once it's out.
    assert.equal(run('expect', feed, '--build', '7', '--version', '1.7.0', '--channel', 'beta', '--number', '1', '--length', '1234', '--signature', SIGNATURE_B).status, 0)
    const asStable = run('expect', feed, '--build', '7', '--version', '1.7.0')
    assert.equal(asStable.status, 1)
    assert.match(asStable.stderr, /build 7 is in the beta channel, expected no channel \(stable\)/)
    assert.equal(JSON.parse(run('show', feed, '--build', '7').stdout).signature, SIGNATURE_B)
    assert.equal(run('show', feed, '--build', '9').status, 1)
    // What test-update.sh asks of its feeds.
    assert.equal(run('offer', feed, '--build', '6').status, 1)
    assert.equal(run('offer', feed, '--build', '6', '--channel', 'beta').stdout.trim(), '1.7.0 Beta 1 (7)')
    // Mistakes are refused, and leave the feed alone.
    for (const more of [['--channel', 'beta'], ['--number', '2'], ['--channel', 'alpha', '--number', '1'], ['--channel', 'beta', '--number', '0']]) {
      const refused = add('1.7.0', '9', SIGNATURE_A, ...more)
      assert.equal(refused.status, 2, more.join(' '))
      assert.equal(readFileSync(feed, 'utf8'), xml)
    }
    if (hasXmllint) assert.equal(spawnSync('xmllint', ['--noout', feed]).status, 0)
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
})
