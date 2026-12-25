// Checks the feature map (features.mjs) against the repository, so it can't
// go stale: every home is a page, every code glob matches a file, every
// guide page and every setting belongs to a feature, every module and VelaUI
// folder is claimed, and `covers:` names real features. Then the parts of
// `npm run impact` (impact.mjs) that read pages, scripts and diffs.
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { existsSync, readdirSync, readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import {
  FEATURES,
  GENERAL_PAGES,
  INTERNAL,
  checkPageCovers,
  featuresForFile,
  featuresForLead,
  featuresForPage,
  featuresForSetting,
  globToRegExp,
  matchesAny,
} from './features.mjs'
import {
  REGENERATE,
  addedLeads,
  changedSettingKeys,
  coversOf,
  iosShots,
  macShotPatterns,
  mediaOf,
  mediaToRetake,
  sitePages,
  titleOf,
  videoFlows,
} from './impact.mjs'

const website = join(dirname(fileURLToPath(import.meta.url)), '..')
const repo = join(website, '..')
const sources = 'Packages/VelaKit/Sources'
const tracked = execFileSync('git', ['-C', repo, 'ls-files'], { encoding: 'utf8' }).split('\n').filter(Boolean)
const features = Object.entries(FEATURES)
const pages = sitePages()

// ─── The map ─────────────────────────────────────────────────────────────

test('every feature has an id, a label, homes, code, settings and changelog patterns', () => {
  assert.ok(features.length >= 30 && features.length <= 50, `${features.length} features; keep the map coarse`)
  for (const [id, feature] of features) {
    assert.match(id, /^[a-z0-9]+(-[a-z0-9]+)*$/, `${id}: ids are lowercase words joined by hyphens (they're GitHub labels too)`)
    assert.ok(id.length <= 50, `${id}: GitHub labels are 50 characters at most`)
    assert.ok(typeof feature.label === 'string' && feature.label.length > 0 && feature.label.length <= 100, `${id}: a label of 1–100 characters`)
    assert.ok(feature.home.length > 0, `${id}: no home page`)
    assert.ok(feature.code.length > 0, `${id}: no code`)
    assert.ok(Array.isArray(feature.settings), `${id}: settings must be a list (empty for none)`)
    assert.ok(feature.changelog.length > 0 && feature.changelog.every((p: unknown) => p instanceof RegExp), `${id}: changelog must be patterns`)
  }
})

test('every home is a page of the site', () => {
  for (const [id, feature] of features) {
    for (const home of feature.home) assert.ok(existsSync(join(website, `${home}.md`)), `${id}: home ${home} has no website/${home}.md`)
  }
})

test('every code glob matches a file, so none is stale', () => {
  for (const [id, feature] of features) {
    for (const glob of feature.code) assert.ok(tracked.some((file) => matchesAny(file, [glob])), `${id}: ${glob} matches no file in the repository`)
  }
  for (const glob of INTERNAL) assert.ok(tracked.some((file) => matchesAny(file, [glob])), `INTERNAL: ${glob} matches no file`)
})

test('every module, and every folder of VelaUI, is claimed by a feature or INTERNAL', () => {
  const claimed = (folder: string) => tracked.some((file) => file.startsWith(`${folder}/`) && (featuresForFile(file).length > 0 || matchesAny(file, INTERNAL)))
  const folders = (dir: string) => readdirSync(join(repo, dir), { withFileTypes: true }).filter((entry) => entry.isDirectory()).map((entry) => `${dir}/${entry.name}`)
  for (const folder of [...folders(sources), ...folders(`${sources}/VelaUI`)]) {
    assert.ok(claimed(folder), `${folder} belongs to no feature: add its code to one in website/scripts/features.mjs, or to INTERNAL`)
  }
})

test('every Swift file in the app belongs to a feature or INTERNAL', () => {
  const app = tracked.filter((file) => /^(Packages\/VelaKit\/Sources|Vela|Vela-iOS|Vela-AppStore)\/.*\.swift$/.test(file))
  const unclaimed = app.filter((file) => !featuresForFile(file).length && !matchesAny(file, INTERNAL))
  assert.deepEqual(unclaimed, [], 'add each to a feature\'s code in website/scripts/features.mjs, or to INTERNAL')
})

test('every guide, customize and help page belongs to a feature, or is general', () => {
  for (const page of GENERAL_PAGES) assert.ok(existsSync(join(website, `${page}.md`)), `GENERAL_PAGES: ${page} isn't a page`)
  for (const { page, features: ids } of pages.filter((p) => /^(guide|customize|help)\//.test(p.page))) {
    assert.ok(ids.length > 0 || GENERAL_PAGES.includes(page), `${page} covers no feature: make it a feature's home, give it covers: […], or add it to GENERAL_PAGES`)
  }
})

test('covers: names real features, and only pages outside their homes', () => {
  for (const { page, covers } of pages) {
    assert.doesNotThrow(() => checkPageCovers({ covers }, `${page}.md`))
    for (const id of covers) assert.ok(!FEATURES[id].home.includes(page), `${page}: covers ${id}, but it's already a home of ${id}`)
  }
  assert.throws(() => checkPageCovers({ covers: ['tiles', 'tilez'] }, 'guide/x.md'), /guide\/x\.md: covers: "tilez" isn't a feature.*Use one of: .*\btiles\b/)
  assert.doesNotThrow(() => checkPageCovers({}, 'guide/x.md'))
  assert.throws(() => checkPageCovers({ covers: 'nope' }, 'guide/x.md'), /"nope"/)
})

test('every setting belongs to a feature, and every settings prefix to a setting', () => {
  const files = ['VelaStore/SettingKeys.swift', 'VelaStore/NavigationSettings.swift', 'VelaStore/TileSettings.swift', 'VelaStore/Sync/SyncSettings.swift', 'VelaStore/WindowSizeSettings.swift']
  const keys = files.flatMap((file) => [...readFileSync(join(repo, sources, file), 'utf8').matchAll(/\.init\(\s*"([a-zA-Z]+\.[a-zA-Z.]+)",\s*default:/g)].map((m) => m[1]))
  assert.ok(keys.length > 100, `only ${keys.length} settings found; have the sources changed shape?`)
  for (const key of keys) assert.ok(featuresForSetting(key).length > 0, `${key} belongs to no feature: add it (or its prefix) to a feature's settings`)
  for (const [id, feature] of features) {
    for (const prefix of feature.settings) assert.ok(keys.some((key) => key === prefix || key.startsWith(prefix)), `${id}: settings ${prefix} matches no setting`)
  }
})

test('every developer doc a feature names exists, anchors included', () => {
  // GitHub's anchors: lowercase, punctuation dropped, spaces as hyphens.
  const slug = (heading: string) => heading.trim().toLowerCase().replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/\s/g, '-')
  for (const [id, feature] of features) {
    for (const doc of feature.dev ?? []) {
      const [path, anchor] = doc.split('#')
      assert.ok(existsSync(join(repo, path)), `${id}: ${path} doesn't exist`)
      if (anchor) {
        const anchors = [...readFileSync(join(repo, path), 'utf8').matchAll(/^#+ (.+)$/gm)].map((m) => slug(m[1]))
        assert.ok(anchors.includes(anchor), `${id}: ${path} has no heading #${anchor}`)
      }
    }
  }
})

test('npm run impact knows every file generate.mjs reads', () => {
  const generate = readFileSync(join(website, 'scripts/generate.mjs'), 'utf8') + readFileSync(join(website, 'scripts/known-networks.mjs'), 'utf8')
  const read = [
    ...[...generate.matchAll(/read\('([^']+)'\)/g)].map((m) => m[1]),
    ...[...generate.matchAll(/(?:catalogPath|KNOWN_NETWORKS_SOURCE) = '([^']+)'/g)].map((m) => m[1]),
    ...[...generate.matchAll(/join\(sources, '([^']+)'\)/g)].map((m) => `${sources}/${m[1]}/x.json`),
    ...[...generate.matchAll(/join\(website, '(\.vitepress\/[^']+)'\)/g)].map((m) => `website/${m[1]}`),
  ]
  assert.ok(read.length >= 14, `only ${read.length} sources found in generate.mjs`)
  for (const path of read) assert.ok(matchesAny(path, REGENERATE[0].sources), `generate.mjs reads ${path}; add it to REGENERATE in impact.mjs`)
})

// ─── Matching ────────────────────────────────────────────────────────────

test('globs: ** spans folders, * stays in one, braces choose', () => {
  assert.ok(globToRegExp('a/**').test('a/b/c.swift'))
  assert.ok(globToRegExp('a/**/c.swift').test('a/c.swift'))
  assert.ok(globToRegExp('a/**/c.swift').test('a/b/d/c.swift'))
  assert.ok(!globToRegExp('a/*.swift').test('a/b/c.swift'))
  assert.ok(globToRegExp('a/{B,C}.swift').test('a/C.swift'))
  assert.ok(!globToRegExp('a/{B,C}.swift').test('a/D.swift'))
  assert.ok(globToRegExp('a/{x.md,y/**}').test('a/y/z/w.png'))
  assert.ok(!globToRegExp('a.b').test('aXb'))
})

test('files, settings, pages and changelog leads map to their features', () => {
  assert.deepEqual(featuresForFile(`${sources}/VelaUI/Chat/Tiles/TileArea.swift`), ['tiles'])
  assert.ok(featuresForFile(`${sources}/VelaUI/Tabs/TabFit.swift`).includes('tab-stacks'))
  assert.deepEqual(featuresForFile('Packages/VelaKit/Tests/VelaUITests/TabFitTests.swift'), [])
  assert.ok(featuresForSetting('tabs.placement').includes('tab-stacks'))
  assert.ok(featuresForSetting('navigation.tileGap').includes('tiles'))
  assert.ok(!featuresForSetting('appearance.appIcon').includes('themes'))
  assert.deepEqual(featuresForPage('guide/tiles', ['tab-stacks']), ['tiles', 'tab-stacks'])
  assert.ok(featuresForLead('Tiles: several conversations at once.').includes('tiles'))
  assert.ok(featuresForLead('Reconnecting to a bouncer fetches everything you missed.').includes('bouncers'))
  assert.ok(featuresForLead('`/mode #channel` shows the channel\'s modes').includes('slash-commands'))
})

// ─── Reading pages ───────────────────────────────────────────────────────

test('covers: inline, one id, or a block list; and the title', () => {
  assert.deepEqual(coversOf('---\ntitle: X\ncovers: [tiles, tab-stacks]\n---\n'), ['tiles', 'tab-stacks'])
  assert.deepEqual(coversOf('---\ncovers: tiles\n---\n'), ['tiles'])
  assert.deepEqual(coversOf("---\ncovers:\n  - tiles\n  - 'tab-stacks'\ntitle: X\n---\n"), ['tiles', 'tab-stacks'])
  assert.deepEqual(coversOf('---\ntitle: X\n---\ncovers: [tiles]\n'), [])
  assert.equal(titleOf('---\ntitle: "Tab Stacks"\n---\n'), 'Tab Stacks')
  assert.equal(titleOf('# Changelog\n'), 'Changelog')
})

test('a page\'s screenshots and clips, with the devices each is for', () => {
  const page = [
    '---', 'devices: [mac, ipad]', '---',
    '<Screenshot src="/screenshots/tabs-bottom.webp" light="/screenshots/tabs-day.webp" alt="a > b" />',
    '::: device mac',
    '<Screenshot src="/screenshots/theme-editor.webp" alt="x" />',
    '::: tip',
    'Inside a tip, still the Mac.',
    ':::',
    '<DeviceVideo name="tiles" />',
    ':::',
    '<Screenshot device="iphone" src="/screenshots/ios/iphone-sidebar.webp" />',
    '<Screenshot shared src="/screenshots/app-icons.webp" />',
    '<Screenshot',
    '  src="/screenshots/discover.webp"',
    '  devices="touch"',
    '/>',
    '<ShowcaseRow eyebrow="Tiles" video="tiles" iphone="/screenshots/ios/iphone-tiles.webp" themes="nord,dracula"',
    '  src="/screenshots/home-night.webp">',
    '<LayoutShowcase />',
  ].join('\n')
  const { screenshots, videos, layoutShowcase } = mediaOf(page)
  const shot = (name: string) => screenshots.find((s: { name: string }) => s.name === name)
  assert.deepEqual(shot('tabs-bottom').devices, ['mac', 'ipad'])
  assert.ok(shot('tabs-day'), 'the light picture counts too')
  assert.deepEqual(shot('theme-editor').devices, ['mac'])
  assert.deepEqual(videos[0], { name: 'tiles', devices: ['mac'] })
  assert.equal(shot('iphone-sidebar').device, 'iphone')
  assert.equal(shot('app-icons').shared, true)
  assert.deepEqual(shot('discover').devices, ['iphone', 'ipad'])
  assert.deepEqual(shot('home-night').devices, ['mac'])
  assert.equal(shot('iphone-tiles').device, 'iphone')
  assert.ok(shot('theme-nord') && shot('theme-dracula'))
  assert.equal(videos[1].name, 'tiles')
  assert.equal(layoutShowcase, true)
})

test('the screenshot and clip scripts\' names are read from the scripts', () => {
  const mac = macShotPatterns()
  for (const name of ['tiles-grid', 'settings-presets', 'settings-json-hover', 'theme-nord', 'preset-modern']) assert.ok(mac.some((p: RegExp) => p.test(name)), `screenshots.sh makes ${name}`)
  assert.ok(!mac.some((p: RegExp) => p.test('app-icons')), 'app-icons is drawn by hand')
  const ios = iosShots()
  assert.equal(ios.get('iphone-tiles-tabs'), 'tiles-tabs')
  assert.equal(ios.get('ipad-tiles-grid'), 'tiles-grid')
  assert.equal(ios.get('iphone-sidebar'), 'iphone-sidebar')
  assert.equal(ios.has('iphone-tiles-grid'), false, 'tiles-grid is only on iPad')
  const flows = videoFlows()
  assert.deepEqual(flows.get('tiles'), ['ipad', 'mac'])
  assert.deepEqual(flows.get('find-in-conversation'), ['mac'])
  assert.deepEqual(flows.get('recap'), ['mac', 'iphone', 'ipad'])
})

test('what to retake: each script\'s names, and what no script makes', () => {
  const retake = mediaToRetake([mediaOf(['<Screenshot src="/screenshots/tiles-grid.webp" />', '<Screenshot shared src="/screenshots/app-icons.webp" />', '<DeviceVideo name="tiles" devices="mac" />', '<DeviceVideo name="nope" />'].join('\n'))])
  assert.deepEqual(retake.mac, ['tiles-grid'])
  assert.deepEqual(retake.touch, ['tiles-grid'])
  assert.deepEqual(retake.clips, [{ name: 'tiles', devices: ['mac'] }])
  assert.deepEqual(retake.byHand, ['app-icons (the same on every device)', 'nope (clip)'])
})

// ─── Reading diffs ───────────────────────────────────────────────────────

test('settings keys a change adds, removes and changes', () => {
  const key = (property: string, key: string, summary: string) => `    public static var ${property}: SettingKey<Bool> {\n        .init("${key}", default: false,\n              summary: "${summary}")\n    }\n`
  const before = `extension SettingKey where Value == Bool {\n${key('tabsA', 'tabs.a', 'A.')}${key('tabsB', 'tabs.b', 'B.')}${key('tabsC', 'tabs.c', 'C.')}}\n`
  const after = `extension SettingKey where Value == Bool {\n${key('tabsA', 'tabs.a', 'A, now longer.')}${key('tabsC', 'tabs.c', 'C.')}${key('tabsD', 'tabs.d', 'D.')}}\n`
  // tabs.a's summary (line 4) changed, tabs.b (lines 6–9) went, tabs.d (new lines 10–13) came.
  const diff = ['@@ -4 +4 @@', '-              summary: "A.")', '+              summary: "A, now longer.")', '@@ -6,4 +5,0 @@', '-    public static var tabsB…', '@@ -13,0 +10,4 @@', '+    public static var tabsD…'].join('\n')
  assert.deepEqual(changedSettingKeys(before, after, diff), { added: ['tabs.d'], removed: ['tabs.b'], changed: ['tabs.a'] })
  // A line that names a key or its property, as SettingCommands.swift's device lists do.
  assert.deepEqual(changedSettingKeys('', '', '@@ -3 +3 @@\n-    "tabs.placement",\n+    "chat.layout",').changed, ['chat.layout', 'tabs.placement'])
})

test('the CHANGELOG leads a diff adds', () => {
  const diff = ['@@ -5,0 +6,2 @@', '+- **Tiles: several conversations at once.** One window…', '+  More about it.', '-- **An old entry.** Gone.', ' - **Context.** Unchanged.'].join('\n')
  assert.deepEqual(addedLeads(diff), ['Tiles: several conversations at once.'])
})
