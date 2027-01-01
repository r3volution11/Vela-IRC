// Generates the reference partials the site includes, straight from the
// app's sources, so the website can't drift from the code:
//
//   _generated/settings.md       every settings.json key (SettingKeys.swift, NavigationSettings.swift, TileSettings.swift, SyncSettings.swift, and WindowSizeSettings.swift once its switch is on), badged for the Mac or iPhone and iPad (SettingCommands.swift)
//   _generated/presets.md        what each preset choice sets (Presets.swift)
//   _generated/theme-tokens.md   the token reference (docs/THEMES.md, between its TOKEN TABLE markers)
//   _generated/themes.md         the built-in theme gallery (BuiltInThemes/*.json, docs/THEMES.md, docs/THEME-CREDITS.md)
//   _generated/theme-swatches.json  each built-in theme's name, type and four main colors (the home page's theme menu)
//   _generated/known-networks.json  the networks Vela knows, so the join page names them as Vela does (KnownNetworks.swift)
//   _generated/image-sizes.json  the pixel size of each picture and clip in public/, so pages reserve their space
//   _generated/large-images.json the large copies of the site's pictures (public/screenshots/large), for the lightbox
//
// It also checks that the home page's layout showcase
// (.vitepress/theme/layoutShowcase.json) names real themes and settings,
// and warns about any of its screenshots that scripts/screenshots.sh hasn't
// made yet.
//
// reference/media-sites.md is generated from MediaSites.swift too, but by
// Swift (`vela-media-tool docs --write`), so it's committed; this only checks
// that its generated part is there.
//
// It also warns when a slash command or keyboard shortcut in the app isn't
// mentioned on the corresponding reference page.
//
// Runs before `vitepress dev` and `vitepress build` (see package.json). It
// fails loudly when a source file changes shape, rather than publishing a
// silently incomplete reference.

import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { KNOWN_NETWORKS_SOURCE, parseKnownNetworks } from './known-networks.mjs'
import { imageSize, mp4Info } from './media.mjs'

const website = join(dirname(fileURLToPath(import.meta.url)), '..')
const repo = join(website, '..')
const out = join(website, '_generated')
const sources = join(repo, 'Packages/VelaKit/Sources')

const read = (path) => readFileSync(join(repo, path), 'utf8')

function fail(message) {
  console.error(`generate: ${message}`)
  process.exit(1)
}

const warnings = []
const warn = (message) => warnings.push(message)

/** Escapes text for a Markdown table cell (and for Vue, which compiles the page). */
const cell = (text) =>
  String(text).replace(/\|/g, '\\|').replace(/\n/g, ' ').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/\{\{/g, '{&#123;')

/** Swift string literal contents → text, `\u{2060}` escapes included. */
const unescapeSwift = (text) =>
  text.replace(/\\u\{([0-9A-Fa-f]+)\}/g, (_, hex) => String.fromCodePoint(parseInt(hex, 16))).replace(/\\(["\\])/g, '$1')

/** Strips JSONC comments and trailing commas, leaving strings alone. */
function parseJSONC(text) {
  let result = ''
  let inString = false
  for (let i = 0; i < text.length; i++) {
    const c = text[i]
    if (inString) {
      result += c
      if (c === '\\') result += text[++i]
      else if (c === '"') inString = false
    } else if (c === '"') {
      inString = true
      result += c
    } else if (c === '/' && text[i + 1] === '/') {
      while (i < text.length && text[i] !== '\n') i++
      result += '\n'
    } else if (c === '/' && text[i + 1] === '*') {
      i = text.indexOf('*/', i + 2) + 1
      if (i === 0) break
    } else {
      result += c
    }
  }
  return JSON.parse(result.replace(/,(\s*[}\]])/g, '$1'))
}

mkdirSync(out, { recursive: true })

// ─── Settings ────────────────────────────────────────────────────────────

const settingKeysSwift = read('Packages/VelaKit/Sources/VelaStore/SettingKeys.swift')
const navigationSwift = read('Packages/VelaKit/Sources/VelaStore/NavigationSettings.swift')
// Tiling's settings, kept in a file of their own while tiling is built
// (and listed by the app only while it's on): documented with the rest.
const tileSwift = read('Packages/VelaKit/Sources/VelaStore/TileSettings.swift')
const syncSwift = read('Packages/VelaKit/Sources/VelaStore/Sync/SyncSettings.swift')
// The window sizes' settings (Vela 2.7), in a file of their own while
// they're built: documented only once their switch is on.
const windowSizeSwift = read('Packages/VelaKit/Sources/VelaStore/WindowSizeSettings.swift')
// The Custom layout's formats (chat.customFormat's values).
const customFormatSwift = read('Packages/VelaKit/Sources/VelaStore/CustomMessageFormat.swift')
const settingsSwift = [settingKeysSwift, navigationSwift, tileSwift, syncSwift, windowSizeSwift, customFormatSwift].join('\n')

/**
 * Whether a feature's switch is on in its Swift file: `enum TilingFeature {
 * public static let isEnabled = true`. A feature's settings are listed by
 * the app only while it is (`SettingsCatalog.all`), and documented here
 * only then, so the site never names settings a release doesn't have.
 */
function featureIsEnabled(swift, feature) {
  const value = swift.match(new RegExp(`enum ${feature}\\b[^{]*\\{[\\s\\S]*?public static let isEnabled(?::\\s*Bool)?\\s*=\\s*(true|false)\\b`))?.[1]
  if (value === undefined) fail(`couldn't find ${feature}.isEnabled; has its file changed shape?`)
  return value === 'true'
}
const tilingIsEnabled = featureIsEnabled(tileSwift, 'TilingFeature')
const windowSizesAreEnabled = featureIsEnabled(windowSizeSwift, 'WindowSizeFeature')

// Enums stored as strings: `public enum ChatLayout: String, … { case classic … }`.
// `enums` holds each one's values as written in settings.json; `enumCases`
// maps its Swift case names to them (`case host = "*!*@host"`).
const enums = new Map()
const enumCases = new Map()
for (const [, name, body] of settingsSwift.matchAll(/public enum (\w+): String[^{]*\{(.*?)\n\}/gs)) {
  const cases = [...body.matchAll(/^\s*case (\w+)(?:\s*=\s*"([^"]*)")?\s*$/gm)].map((m) => ({ name: m[1], value: m[2] ?? m[1] }))
  enums.set(name, cases.map((c) => c.value))
  enumCases.set(name, new Map(cases.map((c) => [c.name, c.value])))
}

// `public static var chatLayout: SettingKey<ChatLayout> { .init("chat.layout", default: .grouped, summary: "…") }`
const keyDefinitions = new Map()
const keyRE = /public static var (\w+): SettingKey<(.+?)> \{\s*\.init\(\s*"([^"]+)",\s*default:\s*(.+?),\s*summary:\s*"((?:[^"\\]|\\.)*)"\s*\)/gs
for (const [, property, type, key, rawDefault, summary] of settingsSwift.matchAll(keyRE)) {
  keyDefinitions.set(property, { property, type, key, rawDefault: rawDefault.trim(), summary: unescapeSwift(summary) })
}

// Display order: SettingsCatalog.all, then NavigationSettingsCatalog.descriptors,
// TileSettingsCatalog.descriptors, SyncSettingsCatalog.descriptors and
// WindowSizeSettingsCatalog.descriptors (the features' only while they're on).
const catalogBody = (swift, marker) => {
  const start = swift.indexOf(marker)
  if (start < 0) fail(`couldn't find ${marker}`)
  // The array literal ends at the first `]` after the marker's own `[…]`.
  return swift.slice(start, swift.indexOf(']', start + marker.length))
}
function tileCatalogBody() {
  const start = tileSwift.indexOf('public static var descriptors: [SettingDescriptor]')
  const end = tileSwift.indexOf('static let numberRanges', start)
  if (start < 0 || end < 0) fail("couldn't find TileSettingsCatalog.descriptors; has TileSettings.swift changed shape?")
  return tileSwift.slice(start, end)
}
function windowSizeCatalogBody() {
  // Its list starts with a guard too; it ends at `allDescriptors`.
  const start = windowSizeSwift.indexOf('public static var descriptors: [SettingDescriptor]')
  const end = windowSizeSwift.indexOf('static var allDescriptors', start)
  if (start < 0 || end < 0) fail("couldn't find WindowSizeSettingsCatalog.descriptors; has WindowSizeSettings.swift changed shape?")
  return windowSizeSwift.slice(start, end)
}
const order = [
  ...catalogBody(settingKeysSwift, 'public static var all: [SettingDescriptor]').matchAll(/SettingKey\.(\w+)\.descriptor/g),
  ...catalogBody(navigationSwift, 'static var descriptors: [SettingDescriptor]').matchAll(/SettingKey\.(\w+)\.descriptor/g),
  // Its list starts with `guard TilingFeature.isEnabled else { return [] }`,
  // whose `]` would end catalogBody's: read up to its number ranges instead.
  ...(tilingIsEnabled ? tileCatalogBody().matchAll(/SettingKey\.(\w+)\.descriptor/g) : []),
  ...catalogBody(syncSwift, 'static var descriptors: [SettingDescriptor]').matchAll(/SettingKey\.(\w+)\.descriptor/g),
  ...(windowSizesAreEnabled ? windowSizeCatalogBody().matchAll(/SettingKey\.(\w+)\.descriptor/g) : []),
].map((m) => m[1])

if (order.length < 40) fail(`only ${order.length} settings found in the catalog; has SettingKeys.swift changed shape?`)
const missing = order.filter((property) => !keyDefinitions.has(property))
if (missing.length) fail(`couldn't parse the definition of ${missing.join(', ')}`)

/** `[DockBadgeCount]` → `DockBadgeCount`: the enum a list of choices holds, if it is one. */
const listEnum = (type) => {
  const element = type.match(/^\[(\w+)\]$/)?.[1]
  return element && enums.has(element) ? element : undefined
}

function settingDefault(definition) {
  const { rawDefault: written, type } = definition
  // A named constant: `SyncGroup.deviceOnlyByDefault` → its `static let … = [...]`.
  let rawDefault = written
  const constant = written.match(/^([A-Z]\w*)\.([a-z]\w*)$/)
  if (constant) {
    // One for the Mac and one for iPhone and iPad:
    // `#if os(macOS) static let x = .a #else static let x = .b #endif`.
    const perPlatform = settingsSwift.match(
      new RegExp(`#if os\\(macOS\\)\\s*(?:public )?static let ${constant[2]}(?::[^=\\n]+)?\\s*=\\s*([^\\n]+)\\s*#else\\s*(?:public )?static let ${constant[2]}(?::[^=\\n]+)?\\s*=\\s*([^\\n]+)\\s*#endif`),
    )
    if (perPlatform) {
      const [mac, touch] = [perPlatform[1], perPlatform[2]].map((value) => settingDefault({ ...definition, rawDefault: value.trim() }))
      return { mac, touch }
    }
    const definitionMatch = settingsSwift.match(new RegExp(`static let ${constant[2]}(?::[^=\\n]+)?\\s*=\\s*([^\\n]+)`))
    if (!definitionMatch) fail(`can't find the constant ${written}`)
    rawDefault = definitionMatch[1].trim()
  }
  if (rawDefault === '[:]') return '{}'
  if (rawDefault === '[]') return '[]'
  // A list of choices: `[.mentions, .privateMessages]`.
  const element = listEnum(type)
  if (element && rawDefault.startsWith('[')) {
    const values = rawDefault.slice(1, -1).split(',').map((item) => item.trim()).filter(Boolean)
    const written = values.map((value) => (value.startsWith('.') ? enumCases.get(element).get(value.slice(1)) : undefined))
    values.forEach((value, index) => {
      if (written[index] === undefined) fail(`unknown default ${value} for ${type}`)
    })
    return `[${written.map((value) => JSON.stringify(value)).join(', ')}]`
  }
  if (rawDefault.startsWith('.')) {
    const value = enumCases.get(type)?.get(rawDefault.slice(1))
    if (value === undefined) fail(`unknown default ${rawDefault} for ${type}`)
    return JSON.stringify(value)
  }
  if (rawDefault.startsWith('"')) return JSON.stringify(unescapeSwift(rawDefault.slice(1, -1)))
  if (/^(true|false|-?[\d.]+)$/.test(rawDefault)) return rawDefault
  fail(`can't read default value ${rawDefault}`)
}

const escapeHTML = (text) =>
  String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/\{\{/g, '{&#123;').replace(/\*/g, '&#42;')

function settingType({ type }) {
  // Stored as true/false; a missing key or "system" follows the system's own setting.
  if (type === 'SystemFollowingBool') return 'Boolean, or <code>"system"</code> to follow the system'
  if (enums.has(type)) return `One of ${enums.get(type).map((value) => `<code>"${escapeHTML(value)}"</code>`).join(', ')}`
  const element = listEnum(type)
  if (element) return `Array of any of ${enums.get(element).map((value) => `<code>"${escapeHTML(value)}"</code>`).join(', ')}`
  return {
    String: 'String',
    Bool: 'Boolean',
    Double: 'Number',
    Int: 'Integer',
    '[String]': 'Array of strings',
    '[String: JSONValue]': 'Object',
    '[AIProviderEntry]': 'Array of provider objects',
  }[type] ?? fail(`unknown setting type ${type}`)
}

// Allowed number ranges: `"chat.fontSize": 9...28,` in SettingsMetadata.numberRanges.
const metadataSwift = read('Packages/VelaKit/Sources/VelaStore/SettingsMetadata.swift')
const rangesStart = metadataSwift.indexOf('static let numberRanges')
if (rangesStart < 0) fail("couldn't find SettingsMetadata.numberRanges")
const rangesBody = metadataSwift.slice(rangesStart, metadataSwift.indexOf(']', metadataSwift.indexOf('= [', rangesStart) + 3))
// TileSettingsCatalog.numberRanges has tiling's, in the same form.
const tileRangesStart = tileSwift.indexOf('static let numberRanges')
if (tileRangesStart < 0) fail("couldn't find TileSettingsCatalog.numberRanges")
const tileRangesBody = tileSwift.slice(tileRangesStart, tileSwift.indexOf(']', tileSwift.indexOf('= [', tileRangesStart) + 3))
const numberRanges = new Map(
  [...(rangesBody + '\n' + (tilingIsEnabled ? tileRangesBody : '')).matchAll(/"([^"]+)":\s*(-?[\d_.]+)\.\.\.(-?[\d_.]+)/g)].map(([, key, low, high]) => [
    key,
    [low, high].map((n) => Number(n.replace(/_/g, '')).toLocaleString('en-US')),
  ]),
)
if (numberRanges.size < 5) fail(`only ${numberRanges.size} number ranges found; has SettingsMetadata.swift changed shape?`)

const settings = order.map((property) => {
  const definition = keyDefinitions.get(property)
  const range = numberRanges.get(definition.key)
  const typeLabel = settingType(definition) + (range ? ` from ${range[0]} to ${range[1]}` : '')
  return { ...definition, category: definition.key.split('.')[0], default: settingDefault(definition), typeLabel }
})
for (const key of numberRanges.keys()) {
  if (!settings.some((s) => s.key === key)) fail(`SettingsMetadata.numberRanges or TileSettingsCatalog.numberRanges has unknown key ${key}`)
}
const settingKeys = new Set(settings.map((s) => s.key))

// The settings that mean something on one kind of device only, as the
// command palette knows them: `static let macOnly: Set<String> = [ … ]`,
// `touchOnly`, `padOnly`, `phoneOnly` and `macAndPad` in SettingCommands.swift.
// Each gets a badge beside its key.
const settingCommandsSwift = read('Packages/VelaKit/Sources/VelaUI/Commands/SettingCommands.swift')
function deviceList(name) {
  const body = settingCommandsSwift.match(new RegExp(`static let ${name}: Set<String> = \\[([\\s\\S]*?)\\n\\s*\\]`))?.[1]
  if (body === undefined) fail(`couldn't find SettingCommands.${name}; has SettingCommands.swift changed shape?`)
  // Leave out the comments between the keys.
  const keys = [...body.replace(/\/\/[^\n]*/g, '').matchAll(/"([^"]+)"/g)].map((m) => m[1])
  for (const key of keys) {
    if (!settingKeys.has(key)) fail(`SettingCommands.${name} has unknown key ${key}`)
  }
  return new Set(keys)
}
const macOnlyKeys = deviceList('macOnly')
const touchOnlyKeys = deviceList('touchOnly')
const padOnlyKeys = deviceList('padOnly')
const phoneOnlyKeys = deviceList('phoneOnly')
const macAndPadKeys = deviceList('macAndPad')
// padOnly may be empty (it is since 2.5), and phoneOnly too; the others never are.
if (macOnlyKeys.size === 0 || touchOnlyKeys.size === 0 || macAndPadKeys.size === 0) fail('SettingCommands.macOnly, touchOnly or macAndPad is empty; has SettingCommands.swift changed shape?')
for (const [a, aKeys, b, bKeys] of [
  ['macOnly', macOnlyKeys, 'touchOnly', touchOnlyKeys],
  ['macOnly', macOnlyKeys, 'padOnly', padOnlyKeys],
  ['touchOnly', touchOnlyKeys, 'padOnly', padOnlyKeys],
  ['phoneOnly', phoneOnlyKeys, 'macOnly', macOnlyKeys],
  ['phoneOnly', phoneOnlyKeys, 'touchOnly', touchOnlyKeys],
  ['phoneOnly', phoneOnlyKeys, 'padOnly', padOnlyKeys],
  ['macAndPad', macAndPadKeys, 'macOnly', macOnlyKeys],
  ['macAndPad', macAndPadKeys, 'touchOnly', touchOnlyKeys],
  ['macAndPad', macAndPadKeys, 'padOnly', padOnlyKeys],
  ['macAndPad', macAndPadKeys, 'phoneOnly', phoneOnlyKeys],
]) {
  for (const key of aKeys) {
    if (bKeys.has(key)) fail(`${key} is in both SettingCommands.${a} and ${b}`)
  }
}

/** The badge for a setting of one kind of device, as the sidebar badges pages about one (devices.mts). */
const deviceBadge = (key) => {
  if (macOnlyKeys.has(key)) return ' <span class="device-badge" title="Does something only on a Mac">Mac</span>'
  if (touchOnlyKeys.has(key)) return ' <span class="device-badge" title="Does something only on iPhone and iPad">iPhone &amp; iPad</span>'
  if (padOnlyKeys.has(key)) return ' <span class="device-badge" title="Does something only on iPad">iPad</span>'
  if (phoneOnlyKeys.has(key)) return ' <span class="device-badge" title="Does something only on iPhone">iPhone</span>'
  if (macAndPadKeys.has(key)) return ' <span class="device-badge" title="Does something only on a Mac and an iPad">Mac &amp; iPad</span>'
  return ''
}

const categoryNames = {
  appearance: 'Appearance',
  accessibility: 'Accessibility',
  chat: 'Chat',
  sidebar: 'Sidebar',
  memberList: 'Member list',
  media: 'Media',
  gifs: 'GIFs',
  notifications: 'Notifications',
  dock: 'Dock',
  highlight: 'Highlights',
  activity: 'Activity',
  input: 'Input',
  identity: 'Your Nickname',
  connection: 'Connection',
  discover: 'Discover',
  channels: 'Channels',
  moderation: 'Moderation',
  history: 'History',
  logging: 'Chat logs',
  navigation: 'Navigation',
  tabs: 'Tabs',
  intelligence: 'Intelligence',
  translation: 'Translation',
  updates: 'Updates',
  sync: 'iCloud Sync',
}

/** Links other settings mentioned in a summary to their rows. A `*` stays a star (ban masks like `*!*@host`), not emphasis. */
const linkKeys = (text) =>
  cell(text).replace(/\*/g, '\\*').replace(/\b([a-zA-Z]+\.[a-zA-Z]+)\b/g, (match) => (settingKeys.has(match) ? `[\`${match}\`](#${match})` : match))

const byCategory = new Map()
for (const setting of settings) {
  if (!byCategory.has(setting.category)) byCategory.set(setting.category, [])
  byCategory.get(setting.category).push(setting)
}

let settingsMd = `<!-- Generated by website/scripts/generate.mjs from SettingKeys.swift, NavigationSettings.swift, TileSettings.swift and SyncSettings.swift. Don't edit. -->\n`
for (const [category, entries] of byCategory) {
  settingsMd += `\n## ${categoryNames[category] ?? category}\n\n| Setting | Description |\n| --- | --- |\n`
  for (const s of entries) {
    const key =
      `<a id="${s.key}" class="setting-key" href="#${s.key}"><code>${s.key}</code></a>${deviceBadge(s.key)}` +
      (typeof s.default === 'object'
        ? `<br><span class="setting-default">Default <code>${escapeHTML(s.default.mac)}</code> on the Mac, <code>${escapeHTML(s.default.touch)}</code> on iPhone and iPad</span>`
        : `<br><span class="setting-default">Default <code>${escapeHTML(s.default)}</code></span>`)
    settingsMd += `| ${key} | ${linkKeys(s.summary)}<br><span class="setting-type">${s.typeLabel}</span> |\n`
  }
}
writeFileSync(join(out, 'settings.md'), settingsMd)

// ─── Presets ─────────────────────────────────────────────────────────────

// Settings → Presets' three axes: `public static let sidebar = PresetChoice(axis: .windowLayout, id: …, values: [...])`.
const presetsSwift = read('Packages/VelaKit/Sources/VelaStore/Presets.swift')
const axisTitles = Object.fromEntries(
  [...presetsSwift.matchAll(/case \.(\w+): "([^"]+)"/g)].filter(([, axis]) => ['windowLayout', 'messageStyle', 'density'].includes(axis)).map(([, axis, title]) => [axis, title]),
)
const choiceRE = /public static let (\w+) = PresetChoice\(\s*axis: \.(\w+),\s*id: "([^"]+)",\s*name: "([^"]+)",\s*summary: "((?:[^"\\]|\\.)*)",\s*systemImage: "[^"]*",\s*values: \[(.*?)\]\s*\)/gs
const choices = [...presetsSwift.matchAll(choiceRE)].map(([, , axis, id, name, summary, body]) => ({
  axis,
  id,
  name,
  summary: unescapeSwift(summary),
  values: new Map([...body.matchAll(/"([^"]+)":\s*([^,\n\]]+)/g)].map(([, key, value]) => [key, value.trim()])),
}))
const axes = ['windowLayout', 'messageStyle', 'density']
for (const axis of axes) {
  if (!axisTitles[axis]) fail(`no title for the ${axis} axis in Presets.swift`)
}
const choiceCounts = axes.map((axis) => choices.filter((c) => c.axis === axis).length)
if (choiceCounts.join() !== '4,4,3') fail(`expected 4 window layouts, 4 message styles and 3 densities, found ${choiceCounts.join(', ')}`)

let presetsMd = `<!-- Generated by website/scripts/generate.mjs from Presets.swift. Don't edit. -->\n`
for (const axis of axes) {
  const rows = choices.filter((c) => c.axis === axis)
  const keys = []
  for (const choice of rows) {
    for (const key of choice.values.keys()) {
      if (!settingKeys.has(key)) fail(`preset choice ${choice.id} sets unknown key ${key}`)
      if (!keys.includes(key)) keys.push(key)
    }
  }
  presetsMd += `\n| ${axisTitles[axis]} | ${keys.map((key) => `[\`${key}\`](/reference/settings#${key})`).join(' | ')} |\n| --- |${' --- |'.repeat(keys.length)}\n`
  for (const choice of rows) {
    const values = keys.map((key) => (choice.values.has(key) ? `\`${cell(choice.values.get(key))}\`` : '—'))
    presetsMd += `| **${cell(choice.name)}** | ${values.join(' | ')} |\n`
  }
}
writeFileSync(join(out, 'presets.md'), presetsMd)
writeFileSync(join(out, 'presets.json'), JSON.stringify(choices.map((c) => ({ ...c, values: Object.fromEntries(c.values) })), null, 2))
const presets = choices

// ─── Theme tokens ────────────────────────────────────────────────────────

const themesGuide = read('docs/THEMES.md')
const begin = themesGuide.indexOf('<!-- BEGIN TOKEN TABLE -->')
const end = themesGuide.indexOf('<!-- END TOKEN TABLE -->')
if (begin < 0 || end < begin) fail('docs/THEMES.md is missing its TOKEN TABLE markers')
const tokenTable = themesGuide
  .slice(begin + '<!-- BEGIN TOKEN TABLE -->'.length, end)
  .replace(/^### /gm, '## ')
  .trim()
if ((tokenTable.match(/^\| `/gm) || []).length < 100) fail('the token table in docs/THEMES.md looks incomplete')
writeFileSync(
  join(out, 'theme-tokens.md'),
  `<!-- Generated by website/scripts/generate.mjs from docs/THEMES.md. Don't edit. -->\n\n${tokenTable}\n`,
)

// ─── Supported media sites ───────────────────────────────────────────────

const mediaSites = readFileSync(join(website, 'reference/media-sites.md'), 'utf8')
const mediaBegin = mediaSites.indexOf('<!-- BEGIN MEDIA SITES -->')
const mediaEnd = mediaSites.indexOf('<!-- END MEDIA SITES -->')
if (mediaBegin < 0 || mediaEnd < mediaBegin) fail('reference/media-sites.md is missing its MEDIA SITES markers')
if ((mediaSites.slice(mediaBegin, mediaEnd).match(/^\| \[/gm) || []).length < 8) {
  fail('the site tables in reference/media-sites.md look incomplete; run vela-media-tool docs --write (see CONTRIBUTING.md)')
}

// ─── Built-in themes ─────────────────────────────────────────────────────

const themeDir = join(sources, 'VelaTheme/BuiltInThemes')
const themeFiles = readdirSync(themeDir).filter((f) => f.endsWith('.json'))

// The guide's "Built-in themes" table gives the order and a note for each.
const builtInSection = themesGuide.slice(themesGuide.indexOf('## Built-in themes'), themesGuide.indexOf('## Token reference'))
const guideRows = [...builtInSection.matchAll(/^\| ([^|]+) \| (dark|light) \| `([^`]+)` \| (.+) \|$/gm)].map(([, name, type, file, notes]) => ({
  name: name.trim(),
  type,
  file,
  notes: notes.trim(),
}))
if (guideRows.length !== themeFiles.length) {
  fail(`docs/THEMES.md lists ${guideRows.length} built-in themes but BuiltInThemes has ${themeFiles.length} files`)
}

// Credits for ports: "### Dracula — `dracula.json`" sections with Source and License lines.
const credits = read('docs/THEME-CREDITS.md')
const creditByFile = new Map()
for (const section of credits.split(/^### /m).slice(1)) {
  const heading = section.split('\n')[0]
  const files = [...heading.matchAll(/`([^`]+\.json)`/g)].map((m) => m[1])
  const source = section.match(/Source: (?:[^<\n]*?)<([^>]+)>/)?.[1]
  const license = section.match(/License: ([^\n]+)/)?.[1]?.replace(/&lt;[^&]*&gt;/g, '').replace(/\s*\(<[^>]+>\)/g, '').trim()
  for (const file of files) creditByFile.set(file, { source, license })
}

const hexColor = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/
const swatch = (color, label) =>
  hexColor.test(color ?? '') ? `<span class="swatch" style="background:${color}" title="${label} ${color}"></span>` : ''

let themesMd = `<!-- Generated by website/scripts/generate.mjs from BuiltInThemes/*.json, docs/THEMES.md and docs/THEME-CREDITS.md. Don't edit. -->\n`
let lastFamily = ''
for (const row of guideRows) {
  if (!themeFiles.includes(row.file)) fail(`docs/THEMES.md lists ${row.file}, which isn't a built-in theme`)
  const theme = parseJSONC(readFileSync(join(themeDir, row.file), 'utf8'))
  const id = row.file.replace(/\.json$/, '')
  const c = theme.colors ?? {}
  const family = row.notes.includes('Inspired by Material')
    ? 'Inspired by Material Theme'
    : row.notes.includes('Vela original')
      ? 'Vela originals'
      : 'Ports of editor favorites'
  if (family !== lastFamily) {
    themesMd += `\n## ${family}\n`
    lastFamily = family
  }
  const shot = `/screenshots/theme-${id}.webp`
  if (!existsSync(join(website, 'public', shot))) warn(`no screenshot ${shot}; run website/scripts/screenshots.sh`)

  const credit = creditByFile.get(row.file)
  let creditLine
  if (credit?.license) {
    creditLine = `${row.notes.replace(/\.$/, '')} — ${credit.license}.${credit.source ? ` [Source](${credit.source})` : ''}`
  } else if (family === 'Inspired by Material Theme') {
    creditLine = `${row.notes.replace(/\*\*/g, '')} An original Vela theme; not affiliated with Material Theme.`
  } else {
    creditLine = row.notes.replace(/\*\*/g, '')
  }

  const swatches = [
    swatch(c['window.background'], 'window.background'),
    swatch(c['sidebar.background'], 'sidebar.background'),
    swatch(c['chat.foreground'] ?? c['window.foreground'], 'chat.foreground'),
    swatch(c['accent'], 'accent'),
    swatch(c['chat.link'], 'chat.link'),
    ...(theme.nickColors ?? []).slice(0, 6).map((color) => swatch(color, 'nick color')),
  ].join('')

  themesMd += `
### ${theme.name} {#${id}}

<figure class="theme-shot">
  <a class="zoom-link" href="${shot}" data-zoom-src="${shot}" data-zoom-kind="mac" title="View Larger" aria-haspopup="dialog"><img src="${shot}" alt="Vela with the ${theme.name} theme" width="1200" height="750" loading="lazy"></a>
</figure>
<p class="theme-swatches">${swatches}</p>
<p class="theme-meta"><span>${theme.type === 'dark' ? 'Dark' : 'Light'}</span> · <code>${row.file}</code></p>

${theme.description ?? ''}

<p class="theme-credit">${creditLine.replace(/\[Source\]\(([^)]+)\)/, '<a href="$1">Source</a>').replace(/`([^`]+)`/g, '<code>$1</code>')}</p>
`
}
writeFileSync(join(out, 'themes.md'), themesMd)
writeFileSync(
  join(out, 'theme-names.json'),
  JSON.stringify(Object.fromEntries(guideRows.map((row) => [row.file.replace(/\.json$/, ''), row.name])), null, 2),
)

// The four colors the home page's theme menu shows beside each name: the
// background, the text, the accent and links. (The sidebar's background,
// next in the gallery, is too close to the window's to tell apart that small.)
const themeSwatches = {}
for (const row of guideRows) {
  const theme = parseJSONC(readFileSync(join(themeDir, row.file), 'utf8'))
  const c = theme.colors ?? {}
  const colors = [c['window.background'], c['chat.foreground'] ?? c['window.foreground'], c['accent'], c['chat.link']]
  if (!colors.every((color) => hexColor.test(color ?? ''))) fail(`${row.file} is missing one of its four main colors`)
  themeSwatches[row.file.replace(/\.json$/, '')] = { name: theme.name, type: theme.type, colors }
}
writeFileSync(join(out, 'theme-swatches.json'), JSON.stringify(themeSwatches, null, 2))

// ─── Layout showcase (home page) ─────────────────────────────────────────

// Every screenshot the showcase can show: one per theme, window layout,
// message style and density, and one per theme and option of each "Make It
// Yours" card. scripts/screenshots.sh makes them.
const showcase = JSON.parse(readFileSync(join(website, '.vitepress/theme/layoutShowcase.json'), 'utf8'))
for (const id of [...showcase.themes, showcase.defaultThemes.dark, showcase.defaultThemes.light]) {
  if (!themeSwatches[id]) fail(`layoutShowcase.json names the theme ${id}, which isn't a built-in theme`)
}
let missingShots = 0
const expectShot = (path) => {
  if (!existsSync(join(website, 'public', path))) missingShots++
}
for (const theme of showcase.themes) {
  for (const layout of presets.filter((c) => c.axis === 'windowLayout'))
    for (const style of presets.filter((c) => c.axis === 'messageStyle'))
      for (const density of presets.filter((c) => c.axis === 'density'))
        expectShot(`screenshots/layouts/${theme}-${layout.id}-${style.id}-${density.id}.webp`)
  for (const tweak of showcase.tweaks) for (const option of tweak.options) expectShot(`screenshots/tweaks/${theme}-${tweak.id}-${option.id}.webp`)
}
for (const tweak of showcase.tweaks) {
  if (!settingKeys.has(tweak.key)) fail(`layoutShowcase.json's ${tweak.id} card links to unknown setting ${tweak.key}`)
  if (!tweak.options.some((option) => option.id === tweak.default)) fail(`layoutShowcase.json's ${tweak.id} card has no option ${tweak.default}`)
}
if (missingShots) warn(`${missingShots} layout showcase screenshot(s) missing; run website/scripts/screenshots.sh`)

// ─── Image and clip sizes ────────────────────────────────────────────────

const imageSizes = {}
// The top level, screenshots/ and its folders (ios/…), and videos/ (the
// clips and their posters), but not the layout showcase's 320 shots: it
// sizes those itself, and every entry here ships in the site's JavaScript.
// An entry is also how <Screenshot> and <DeviceVideo> know that a device's
// own picture or clip exists (theme/deviceRules.ts). The large copies have
// a list of their own, below.
const showcaseFolders = new Set(['layouts', 'tweaks', 'large'])
const screenshotFolders = existsSync(join(website, 'public', 'screenshots'))
  ? readdirSync(join(website, 'public', 'screenshots'), { withFileTypes: true })
      .filter((entry) => entry.isDirectory() && !showcaseFolders.has(entry.name))
      .map((entry) => `screenshots/${entry.name}`)
      .sort()
  : []
for (const dir of ['', 'screenshots', ...screenshotFolders, 'videos']) {
  const full = join(website, 'public', dir)
  if (!existsSync(full)) continue
  for (const file of readdirSync(full).filter((f) => /\.(webp|png|mp4)$/.test(f)).sort()) {
    const bytes = readFileSync(join(full, file))
    const size = file.endsWith('.mp4') ? mp4Info(bytes) : imageSize(bytes)
    if (size?.width && size?.height) imageSizes[dir ? `${dir}/${file}` : file] = { width: size.width, height: size.height }
    else if (file.endsWith('.mp4')) warn(`public/${dir}/${file} has no video track the site can read; clips are H.264 MP4s`)
  }
}
writeFileSync(join(out, 'image-sizes.json'), JSON.stringify(imageSizes, null, 2))

// ─── Large copies (the lightbox) ─────────────────────────────────────────

// scripts/screenshots.sh and screenshots-ios.sh keep a large AVIF copy of
// each picture that opens large in public/screenshots/large/, from the same
// capture: large/layouts/x.avif for screenshots/layouts/x.webp, and
// large/ios/ipad-x.avif for screenshots/ios/ipad-x.webp. The lightbox
// (theme/lightbox.ts) loads this list only when it first opens, so it never
// weighs on a page itself, and shows the normal picture wherever there's no
// large copy yet. It's written without spaces: it lists hundreds.
const largeImages = {}
const largeRoot = join(website, 'public', 'screenshots', 'large')
const walkLarge = (dir) => {
  for (const entry of readdirSync(join(largeRoot, dir), { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
    const path = dir ? `${dir}/${entry.name}` : entry.name
    if (entry.isDirectory()) walkLarge(path)
    else if (entry.name.endsWith('.avif')) {
      const normal = `screenshots/${path.replace(/\.avif$/, '.webp')}`
      const size = imageSize(readFileSync(join(largeRoot, path)))
      if (!existsSync(join(website, 'public', normal))) warn(`public/screenshots/large/${path} is a large copy of ${normal}, which isn't there`)
      else if (!size) warn(`public/screenshots/large/${path} has no size the site can read`)
      else largeImages[normal] = { src: `screenshots/large/${path}`, width: size.width, height: size.height }
    }
  }
}
if (existsSync(largeRoot)) walkLarge('')
writeFileSync(join(out, 'large-images.json'), JSON.stringify(largeImages))

// ─── Known networks (the join page) ──────────────────────────────────────

// /join/ names a channel link's network from its server's address, from the
// same list the app uses, and never from anything the link says.
let knownNetworks = []
try {
  knownNetworks = parseKnownNetworks(read(KNOWN_NETWORKS_SOURCE))
} catch (error) {
  fail(error.message)
}
writeFileSync(join(out, 'known-networks.json'), JSON.stringify(knownNetworks, null, 2))

// ─── Coverage checks ─────────────────────────────────────────────────────

// Every slash command the parser accepts should be on the slash commands page.
const inputCommand = read('Packages/VelaKit/Sources/VelaCore/InputCommand.swift')
const parseSwitch = inputCommand.slice(inputCommand.indexOf('switch command {'))
const commandNames = new Set()
for (const [, list] of parseSwitch.matchAll(/^\s*case ((?:"[a-z]+"(?:,\s*)?)+):/gm)) {
  for (const [, name] of list.matchAll(/"([a-z]+)"/g)) commandNames.add(name)
}
if (commandNames.size < 30) fail(`only ${commandNames.size} slash commands found in InputCommand.swift`)
const slashPage = readFileSync(join(website, 'reference/slash-commands.md'), 'utf8')
for (const name of commandNames) {
  if (!new RegExp(`/${name}\\b`).test(slashPage)) warn(`/${name} isn't documented in reference/slash-commands.md`)
}

// Every shortcut in VelaCommandCatalog.Shortcuts should be on the shortcuts page.
const catalogPath = 'Packages/VelaKit/Sources/VelaUI/Commands/VelaCommandCatalog.swift'
if (existsSync(join(repo, catalogPath))) {
  // Vela Dev's Developer menu (`#if DEBUG`) isn't in the app people install.
  const catalog = read(catalogPath).replace(/^[ \t]*#if DEBUG\n[\s\S]*?^[ \t]*#endif\n/gm, '')
  const keyGlyphs = { upArrow: '↑', downArrow: '↓', leftArrow: '←', rightArrow: '→', return: '↩', escape: '⎋', tab: '⇥' }
  const shortcutsPage = readFileSync(join(website, 'reference/keyboard-shortcuts.md'), 'utf8').replace(/−/g, '-')
  const shortcutRE = /static let (\w+) = KeyboardShortcut\((?:"(.)"|\.(\w+)), modifiers: \[?([^\])]*)\]?\)/g
  // Menus need a shifted character (⌘{), not ⇧ and its key; the page
  // shows the keys you press (⇧⌘[), as ShortcutGlyphs does.
  const unshifted = { '{': '[', '}': ']' }
  for (const [, name, written, special, modifiers] of catalog.matchAll(shortcutRE)) {
    const char = written && (unshifted[written] ?? written)
    const shift = modifiers.includes('.shift') || (written && written in unshifted)
    const glyphs =
      (modifiers.includes('.control') ? '⌃' : '') +
      (modifiers.includes('.option') ? '⌥' : '') +
      (shift ? '⇧' : '') +
      (modifiers.includes('.command') ? '⌘' : '') +
      (char ? char.toUpperCase() : keyGlyphs[special] ?? special)
    if (!shortcutsPage.includes(glyphs)) warn(`${glyphs} (${name}) isn't documented in reference/keyboard-shortcuts.md`)
  }
}

for (const message of warnings) console.warn(`generate: warning: ${message}`)
console.log(`generate: ${settings.length} settings, ${presets.length} preset choices, ${guideRows.length} themes, ${commandNames.size} slash commands, ${knownNetworks.length} known networks`)
