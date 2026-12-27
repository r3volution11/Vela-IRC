#!/usr/bin/env node
// Which docs a change touches: the features its files make (features.mjs),
// then the site pages that cover those features (their homes, and pages
// whose `covers:` names them), the screenshots and clips on those pages with
// the commands that retake them, the developer docs about them, what to
// regenerate, and whether CHANGELOG.md says what changed (and whether the
// short notes, RELEASE-NOTES.md, changed too).
//
//   npm run impact -- --diff                  # uncommitted changes, new files included
//   npm run impact -- --range next..my-branch # a branch, from where it left next
//   npm run impact -- Packages/VelaKit/Sources/VelaUI/Tabs/TabFit.swift …
//   … --json                                  # the same, for scripts
//
// It finds what a change is about, not every word that's now wrong: a
// renamed button or setting still needs a search of the pages for its old
// name. It reports and never fails.

import { execFileSync } from 'node:child_process'
import { existsSync, readdirSync, readFileSync } from 'node:fs'
import { dirname, join, relative } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import {
  DOCS,
  FEATURES,
  IGNORED,
  INTERNAL,
  featuresForFile,
  featuresForLead,
  featuresForPage,
  featuresForSetting,
  matchesAny,
} from './features.mjs'

const website = join(dirname(fileURLToPath(import.meta.url)), '..')
const repo = join(website, '..')

const kit = (path) => `Packages/VelaKit/Sources/${path}`

/** The settings sources the reference reads, and where keys are listed by name. */
export const SETTINGS_SOURCES = [
  kit('VelaStore/SettingKeys.swift'),
  kit('VelaStore/NavigationSettings.swift'),
  kit('VelaStore/TileSettings.swift'),
  kit('VelaStore/Sync/SyncSettings.swift'),
  kit('VelaStore/WindowSizeSettings.swift'),
  kit('VelaStore/SettingsMetadata.swift'),
  kit('VelaUI/Commands/SettingCommands.swift'),
]

/** What to run when a generated page's sources change. */
export const REGENERATE = [
  {
    what: 'the settings, presets, themes and networks references, and the slash command and shortcut checks',
    run: 'npm run generate (in website/; docs:build runs it too)',
    // Everything scripts/generate.mjs reads (features.test.ts keeps this in step).
    sources: [
      ...SETTINGS_SOURCES,
      kit('VelaStore/CustomMessageFormat.swift'),
      kit('VelaStore/Presets.swift'),
      kit('VelaTheme/BuiltInThemes/**'),
      kit('VelaCore/Discovery/KnownNetworks.swift'),
      kit('VelaCore/InputCommand.swift'),
      kit('VelaUI/Commands/VelaCommandCatalog.swift'),
      'docs/THEMES.md',
      'docs/THEME-CREDITS.md',
      'website/.vitepress/theme/layoutShowcase.json',
    ],
  },
  {
    what: 'Supported Media Sites (website/reference/media-sites.md)',
    run: 'swift run --package-path Packages/VelaKit vela-media-tool docs --write website/reference/media-sites.md',
    sources: [kit('VelaMedia/MediaSites.swift')],
  },
  {
    what: 'the theme file schema (schemas/vela-theme.schema.json)',
    run: 'swift run --package-path Packages/VelaKit vela-theme-tool schema > schemas/vela-theme.schema.json',
    sources: [kit('VelaTheme/ThemeRegistry.swift')],
  },
]

/** Developer docs for changes that are tooling rather than a feature. */
export const TOOLING_DOCS = [
  { globs: ['scripts/**'], docs: ['scripts/AGENTS.md'] },
  { globs: ['website/scripts/**', 'website/.vitepress/**'], docs: ['website/AGENTS.md'] },
  { globs: ['Packages/VelaKit/Package.swift'], docs: ['docs/ARCHITECTURE.md#module-map'] },
]

/** The Mac app to retake screenshots with (website/AGENTS.md, Screenshots and Clips). */
const MAC_APP = 'build/DerivedData/Build/Products/Debug/Vela.app'

// ─── Pages ───────────────────────────────────────────────────────────────

/** A page's frontmatter block, or ''. */
const frontmatterOf = (text) => text.match(/^---\r?\n([\s\S]*?)\r?\n---/)?.[1] ?? ''

const unquote = (value) => value.trim().replace(/^['"]|['"]$/g, '')

/** A page's `covers`: `covers: tiles`, `covers: [tiles, tab-stacks]` or a block list. */
export function coversOf(text) {
  const front = frontmatterOf(text)
  const inline = front.match(/^covers:[ \t]*(\S.*)$/m)
  if (inline) {
    const value = inline[1].trim()
    return value.startsWith('[') ? value.slice(1, value.lastIndexOf(']')).split(',').map(unquote).filter(Boolean) : [unquote(value)]
  }
  const block = front.match(/^covers:[ \t]*\r?\n((?:[ \t]+-[^\n]*\n?)+)/m)
  return block ? [...block[1].matchAll(/-\s*([^\n]+)/g)].map((m) => unquote(m[1])).filter(Boolean) : []
}

/** A page's title from its frontmatter, or its first heading. */
export function titleOf(text) {
  const title = frontmatterOf(text).match(/^title:\s*(.+)$/m)?.[1]
  return title ? unquote(title) : (text.match(/^# (.+)$/m)?.[1] ?? '')
}

const ALL_DEVICES = ['mac', 'iphone', 'ipad']
const deviceWords = (text) => [...new Set(text.split(/[\s,[\]'"]+/).filter(Boolean).flatMap((word) => (word === 'touch' ? ['iphone', 'ipad'] : [word])))]

/** A tag's attributes: `name="value"` pairs, and bare words as true. */
function attributes(tag) {
  const attrs = {}
  for (const [, name, value] of tag.matchAll(/\s([\w-]+)(?:="([^"]*)")?/g)) attrs[name] = value ?? true
  return attrs
}

const fileName = (src) => src.replace(/^.*\//, '').replace(/\.\w+$/, '')
const string = (value) => (typeof value === 'string' && value ? value : undefined)

/**
 * The screenshots and clips a page shows: each <Screenshot> (its `src`,
 * `light`, and the devices it's for), each <DeviceVideo> (its `name`), the
 * home page's <ShowcaseRow>s (their pictures, clip and theme grid) and
 * whether it has the <LayoutShowcase>. A tag inside a `::: device …` block
 * is for the block's devices.
 */
export function mediaOf(text) {
  // A page about some devices (`devices: [mac]`) shows only theirs.
  const pageDevices = frontmatterOf(text).match(/^devices:[ \t]*(\S.*)$/m)?.[1]
  const everywhere = pageDevices ? deviceWords(pageDevices) : ALL_DEVICES
  const screenshots = []
  const videos = []
  let layoutShowcase = false
  const blocks = []
  const shot = (src, attrs, devices, device) => {
    const name = fileName(src)
    // A picture made for one device (`device="iphone"`, ios/iphone-….webp) is shown as it is.
    screenshots.push({ src, name, shared: attrs.shared === true, device: device ?? (src.includes('/ios/') ? name.split('-')[0] : undefined), devices })
  }
  // Containers (`::: device mac`, `::: tip`) open and close; a device block's devices hold inside it.
  const re = /^[ \t]*:::+[ \t]*([\w-]+)([^\n]*)$|^[ \t]*:::+[ \t]*$|<(Screenshot|DeviceVideo|ShowcaseRow|LayoutShowcase)\b((?:\s+[\w-]+(?:="[^"]*")?)*)\s*\/?>/gm
  for (const [, container, rest, kind, raw] of text.matchAll(re)) {
    if (container) {
      blocks.push(container === 'device' ? deviceWords(rest) : undefined)
      continue
    }
    if (!kind) {
      blocks.pop()
      continue
    }
    const attrs = attributes(raw ?? '')
    const inBlock = blocks.findLast((block) => block)
    const devices = string(attrs.devices) ? deviceWords(attrs.devices) : (inBlock ?? everywhere)
    if (kind === 'DeviceVideo' && string(attrs.name)) videos.push({ name: attrs.name, devices })
    if (kind === 'Screenshot') {
      for (const src of [string(attrs.src), string(attrs.light)].filter(Boolean)) shot(src, attrs, devices, string(attrs.device))
    }
    if (kind === 'ShowcaseRow') {
      // Its `src` is the Mac's (or, with `device`, that device's own);
      // `iphone` and `ipad` name the others' pictures outright.
      const device = string(attrs.device)
      for (const src of [string(attrs.src), string(attrs.light)].filter(Boolean)) shot(src, attrs, device ? [device] : ['mac'], device)
      for (const key of ['iphone', 'ipad', 'ipadLight', 'iphoneLight']) if (string(attrs[key])) shot(attrs[key], attrs, [key.replace('Light', '')], key.replace('Light', ''))
      for (const theme of (string(attrs.themes) ?? '').split(',').filter(Boolean)) shot(`/screenshots/theme-${theme.trim()}.webp`, attrs, ['mac'])
      if (string(attrs.video)) videos.push({ name: attrs.video, devices: everywhere })
    }
    if (kind === 'LayoutShowcase') layoutShowcase = true
  }
  return { screenshots, videos, layoutShowcase }
}

/** Every page of the site: its path under website/ without .md, title, features and media. */
export function sitePages() {
  const skip = new Set(['node_modules', '_generated', 'public', 'scripts', 'README.md', 'AGENTS.md'])
  const walk = (dir) =>
    readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
      if (entry.name.startsWith('.') || skip.has(entry.name)) return []
      const path = join(dir, entry.name)
      if (entry.isDirectory()) return walk(path)
      return entry.name.endsWith('.md') ? [path] : []
    })
  return walk(website)
    .map((file) => {
      const text = readFileSync(file, 'utf8')
      const page = relative(website, file).replace(/\.md$/, '')
      const covers = coversOf(text)
      return { page, file: relative(repo, file), title: titleOf(text), covers, features: featuresForPage(page, covers), ...mediaOf(text) }
    })
    .sort((a, b) => a.page.localeCompare(b.page))
}

// ─── What the scripts make ───────────────────────────────────────────────

/** The Mac screenshots website/scripts/screenshots.sh makes, as patterns for their names. */
export function macShotPatterns(script = readFileSync(join(website, 'scripts/screenshots.sh'), 'utf8')) {
  // `shot "$name" …` inside pane() and json() passes their names on: only names with words of their own count.
  const names = [...script.matchAll(/^\s*(?:shot|pane|json)\s+("?)([^\s"]+)\1\s/gm)].map((m) => m[2]).filter((name) => !name.startsWith('$'))
  return names.map((name) => {
    const pattern = name.split(/\$\{[^}]*\}|\$\w+/).map((part) => part.replace(/[.+*?^$()|[\]\\]/g, '\\$&')).join('.+')
    return new RegExp(`^${pattern}$`)
  })
}

/**
 * The iPhone and iPad screenshots website/scripts/screenshots-ios.sh makes:
 * a map from each file name (iphone-tiles-grid) to the name that retakes
 * it (tiles-grid, which also retakes the other device's).
 */
export function iosShots(script = readFileSync(join(website, 'scripts/screenshots-ios.sh'), 'utf8')) {
  const shots = new Map()
  for (const array of ['shots', 'touch_shots']) {
    const body = script.match(new RegExp(`^${array}=\\(\\n([\\s\\S]*?)^\\)`, 'm'))?.[1] ?? ''
    for (const [, name, devices] of body.matchAll(/^\s*'([\w-]+)\s+(iphone|ipad|both)\b/gm)) {
      if (/^(iphone|ipad|hero)-/.test(name)) {
        shots.set(name, name)
        continue
      }
      for (const device of devices === 'both' ? ['iphone', 'ipad'] : [devices]) shots.set(`${device}-${name}`, name)
    }
  }
  return shots
}

/** The flows website/scripts/videos.sh records, with the devices each has. */
export function videoFlows(script = readFileSync(join(website, 'scripts/videos.sh'), 'utf8')) {
  const flows = script.match(/^flows=\(([\s\S]*?)\)/m)?.[1].split(/\s+/).filter(Boolean) ?? []
  // `typeset -A only_on=(tiles "ipad mac" find-in-conversation mac)`: a flow, then its devices.
  const words = (script.match(/^typeset -A only_on=\(([^)]*)\)/m)?.[1] ?? '').match(/"[^"]*"|\S+/g) ?? []
  const onlyOn = new Map()
  for (let i = 0; i + 1 < words.length; i += 2) onlyOn.set(words[i], words[i + 1].replace(/"/g, '').split(/\s+/).filter(Boolean))
  return new Map(flows.map((flow) => [flow, onlyOn.get(flow) ?? ALL_DEVICES]))
}

/**
 * Where each screenshot and clip on these pages comes from: the names to
 * pass each script, and the ones no script makes.
 */
export function mediaToRetake(pages, scripts = {}) {
  const macPatterns = scripts.macPatterns ?? macShotPatterns()
  const ios = scripts.ios ?? iosShots()
  const flows = scripts.flows ?? videoFlows()
  const mac = new Set()
  const touch = new Set()
  const clips = new Map()
  const byHand = new Set()
  for (const { screenshots, videos, layoutShowcase } of pages) {
    // The home page's layout showcase: screenshots.sh's `layouts` and `tweaks` groups.
    if (layoutShowcase) ['layouts', 'tweaks'].forEach((group) => mac.add(group))
    for (const shot of screenshots) {
      if (shot.shared) {
        byHand.add(`${shot.name} (the same on every device)`)
        continue
      }
      if (shot.device) {
        if (ios.has(shot.name)) touch.add(ios.get(shot.name))
        else byHand.add(shot.name)
        continue
      }
      if (shot.devices.includes('mac')) {
        if (macPatterns.some((pattern) => pattern.test(shot.name))) mac.add(shot.name)
        else byHand.add(shot.name)
      }
      for (const device of ['iphone', 'ipad']) {
        if (shot.devices.includes(device) && ios.has(`${device}-${shot.name}`)) touch.add(ios.get(`${device}-${shot.name}`))
      }
    }
    for (const video of videos) {
      if (flows.has(video.name)) {
        // The devices it's shown on, on any of these pages, that the script records it for.
        const shown = new Set([...(clips.get(video.name) ?? []), ...video.devices])
        clips.set(video.name, flows.get(video.name).filter((device) => shown.has(device)))
      }
      else byHand.add(`${video.name} (clip)`)
    }
  }
  const sorted = (set) => [...set].sort()
  return {
    mac: sorted(mac),
    touch: sorted(touch),
    clips: [...clips].sort(([a], [b]) => a.localeCompare(b)).map(([name, devices]) => ({ name, devices })),
    byHand: sorted(byHand),
  }
}

// ─── Settings keys ───────────────────────────────────────────────────────

const lineAt = (text, index) => text.slice(0, index).split('\n').length

/** Each settings key a Swift source defines, with its property name and the lines of its definition. */
export function settingDefinitions(text) {
  const definitions = []
  const re = /public static var (\w+): SettingKey<[^\n]*\{\s*\.init\(\s*"([^"]+)"[\s\S]*?\n[ \t]*\}/g
  for (const match of text.matchAll(re)) {
    definitions.push({ property: match[1], key: match[2], from: lineAt(text, match.index), to: lineAt(text, match.index + match[0].length) })
  }
  return definitions
}

/** The changed line ranges of a unified diff with no context (`git diff -U0`), on each side, with the changed lines' text. */
export function diffHunks(diff) {
  const hunks = []
  let hunk
  for (const line of diff.split('\n')) {
    const header = line.match(/^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/)
    if (header) {
      const [oldStart, oldCount, newStart, newCount] = [header[1], header[2] ?? '1', header[3], header[4] ?? '1'].map(Number)
      hunk = { old: [oldStart, oldStart + oldCount - 1], new: [newStart, newStart + newCount - 1], oldCount, newCount, lines: [] }
      hunks.push(hunk)
    } else if (hunk && /^[+-]/.test(line) && !/^(\+\+\+|---) /.test(line)) {
      hunk.lines.push(line)
    }
  }
  return hunks
}

/**
 * The settings keys a change to one source adds, removes or changes:
 * definitions it touches, and lines that name a key (`"tabs.placement"`)
 * or a key's property (`SettingKey.tabsPlacement`).
 */
export function changedSettingKeys(oldText, newText, diff) {
  const before = settingDefinitions(oldText)
  const after = settingDefinitions(newText)
  const known = new Map([...before, ...after].map((d) => [d.property, d.key]))
  const keys = new Set([...before, ...after].map((d) => d.key))
  const touched = new Set()
  const overlaps = (definition, [from, to], count) => count > 0 && definition.from <= to && from <= definition.to
  for (const hunk of diffHunks(diff)) {
    for (const d of before) if (overlaps(d, hunk.old, hunk.oldCount)) touched.add(d.key)
    for (const d of after) if (overlaps(d, hunk.new, hunk.newCount)) touched.add(d.key)
    for (const line of hunk.lines) {
      for (const [, key] of line.matchAll(/"([a-zA-Z]+\.[a-zA-Z.]+)"/g)) if (keys.has(key) || featuresForSetting(key).length) touched.add(key)
      for (const [, property] of line.matchAll(/SettingKey\.(\w+)/g)) if (known.has(property)) touched.add(known.get(property))
    }
  }
  const had = new Set(before.map((d) => d.key))
  const has = new Set(after.map((d) => d.key))
  const added = [...touched].filter((key) => has.has(key) && !had.has(key)).sort()
  const removed = [...touched].filter((key) => had.has(key) && !has.has(key)).sort()
  // A key named on a changed line but defined in another file (a device
  // list in SettingCommands.swift, a range in SettingsMetadata.swift) changed.
  const changed = [...touched].filter((key) => !added.includes(key) && !removed.includes(key)).sort()
  return { added, removed, changed }
}

// ─── CHANGELOG.md ────────────────────────────────────────────────────────

/** The bold leads of the entries a CHANGELOG.md diff adds or rewrites. */
export function addedLeads(diff) {
  return [...diff.matchAll(/^\+\s*- \*\*(.+?)\*\*/gm)].map((m) => m[1])
}

// ─── Git ─────────────────────────────────────────────────────────────────

const git = (...args) => execFileSync('git', ['-C', repo, ...args], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 })
const lines = (text) => text.split('\n').filter(Boolean)

/** A file's text at a commit, or in the working tree with no commit; '' when it isn't there. */
function textAt(commit, path) {
  try {
    return commit ? git('show', `${commit}:${path}`) : readFileSync(join(repo, path), 'utf8')
  } catch {
    return ''
  }
}

/**
 * The change to report on: its files, and how to read each one before and
 * after (with --diff, HEAD and the working tree; with --range A..B, where B
 * left A and B).
 */
function changeFrom(args) {
  const option = (name) => {
    const index = args.indexOf(name)
    return index === -1 ? undefined : args[index + 1]
  }
  if (args.includes('--diff')) {
    const files = [...new Set([...lines(git('diff', '--name-only', '--no-renames', 'HEAD')), ...lines(git('ls-files', '--others', '--exclude-standard'))])]
    return { label: 'uncommitted changes', files, before: 'HEAD', after: undefined, diff: (path) => git('diff', '-U0', '--no-renames', 'HEAD', '--', path) }
  }
  const range = option('--range')
  if (range) {
    const [from, to] = range.split(/\.\.\.?/)
    const base = git('merge-base', from, to || 'HEAD').trim()
    const head = git('rev-parse', to || 'HEAD').trim()
    const files = lines(git('diff', '--name-only', '--no-renames', base, head))
    return { label: range, files, before: base, after: head, diff: (path) => git('diff', '-U0', '--no-renames', base, head, '--', path) }
  }
  return { label: 'the files given', files: args.filter((arg) => !arg.startsWith('--')) }
}

// ─── The report ──────────────────────────────────────────────────────────

/** Everything the report says about a change, as data. */
export function impact(change) {
  const pages = sitePages()
  const byFile = change.files.map((file) => ({
    file,
    features: featuresForFile(file),
    docs: matchesAny(file, DOCS),
    internal: matchesAny(file, INTERNAL),
    ignored: matchesAny(file, IGNORED),
  }))

  // Settings keys, from their sources' diffs.
  const settings = { added: [], removed: [], changed: [] }
  if (change.diff) {
    for (const source of SETTINGS_SOURCES.filter((path) => change.files.includes(path))) {
      const keys = changedSettingKeys(textAt(change.before, source), textAt(change.after, source), change.diff(source))
      for (const kind of Object.keys(settings)) settings[kind].push(...keys[kind])
    }
    // A key that moved from one source to another changed.
    const moved = settings.added.filter((key) => settings.removed.includes(key))
    settings.changed.push(...moved)
    settings.added = settings.added.filter((key) => !moved.includes(key))
    settings.removed = settings.removed.filter((key) => !moved.includes(key))
    settings.changed = settings.changed.filter((key) => !settings.added.includes(key) && !settings.removed.includes(key))
    for (const kind of Object.keys(settings)) settings[kind] = [...new Set(settings[kind])].sort()
  }
  const settingKeys = [...settings.added, ...settings.removed, ...settings.changed]

  // Features: from code, and from the settings keys changed.
  const reasons = new Map()
  const reason = (id, why) => {
    if (!reasons.has(id)) reasons.set(id, { files: [], settings: [] })
    reasons.get(id)[why.file ? 'files' : 'settings'].push(why.file ?? why.setting)
  }
  for (const { file, features } of byFile) for (const id of features) reason(id, { file })
  for (const key of settingKeys) for (const id of featuresForSetting(key)) reason(id, { setting: key })
  const features = [...reasons]
    .map(([id, why]) => ({ id, label: FEATURES[id].label, files: why.files.length, settings: [...new Set(why.settings)] }))
    .sort((a, b) => b.files - a.files || a.id.localeCompare(b.id))
  const ids = new Set(features.map((f) => f.id))

  // Pages, and what's on them.
  const changed = new Set(change.files)
  const review = pages
    .filter((page) => page.features.some((id) => ids.has(id)))
    .map((page) => {
      const matched = page.features.filter((id) => ids.has(id))
      return {
        page: page.page,
        file: page.file,
        title: page.title,
        features: matched,
        home: matched.filter((id) => FEATURES[id].home.includes(page.page)),
        changed: changed.has(page.file),
        screenshots: page.screenshots.length,
        videos: page.videos.length,
      }
    })
    .sort((a, b) => b.home.length - a.home.length || b.features.length - a.features.length || a.page.localeCompare(b.page))
  const media = mediaToRetake(pages.filter((page) => review.some((r) => r.page === page.page)))
  // Which of them this change already retook.
  const changedMedia = new Set(change.files.filter((file) => /^website\/public\/(screenshots|videos)\//.test(file)))
  const shotChanged = (name) => changedMedia.has(`website/public/screenshots/${name}.webp`)
  const retaken = {
    // `layouts` and `tweaks` are folders of the home page's showcase.
    mac: media.mac.filter((name) => shotChanged(name) || [...changedMedia].some((file) => file.startsWith(`website/public/screenshots/${name}/`))),
    touch: media.touch.filter((name) => [name, `iphone-${name}`, `ipad-${name}`].some((file) => shotChanged(`ios/${file}`))),
    clips: media.clips.filter(({ name, devices }) => devices.some((device) => changedMedia.has(`website/public/videos/${device}-${name}.mp4`))).map((c) => c.name),
  }

  // Developer docs.
  const dev = new Map()
  for (const { id } of features) for (const doc of FEATURES[id].dev ?? []) dev.set(doc, [...(dev.get(doc) ?? []), id])
  for (const { globs, docs } of TOOLING_DOCS) {
    if (change.files.some((file) => matchesAny(file, globs))) for (const doc of docs) dev.set(doc, [...(dev.get(doc) ?? []), 'tooling'])
  }

  // What to regenerate.
  const regenerate = REGENERATE.map(({ what, run, sources }) => ({ what, run, sources: change.files.filter((file) => matchesAny(file, sources)) })).filter((r) => r.sources.length)

  // The docs the change updates itself.
  const docsChanged = {
    changelog: changed.has('CHANGELOG.md'),
    releaseNotes: changed.has('RELEASE-NOTES.md'),
    readme: changed.has('README.md'),
    roadmap: changed.has('ROADMAP.md'),
    pages: pages.filter((page) => changed.has(page.file)).map((page) => page.page),
    website: change.files.filter((file) => file.startsWith('website/')).length,
    developer: change.files.filter((file) => /^(docs\/.*|CONTRIBUTING|AGENTS|.*\/AGENTS)\.md$/.test(file)),
  }

  // The CHANGELOG entries, and the features no new entry names.
  let changelog
  if (change.diff) {
    const leads = docsChanged.changelog ? addedLeads(change.diff('CHANGELOG.md')) : []
    const named = new Set(leads.flatMap(featuresForLead))
    changelog = {
      leads: leads.map((lead) => ({ lead, features: featuresForLead(lead) })),
      unnamed: features.filter((f) => f.files > 0 && !named.has(f.id)).map((f) => f.id),
    }
  }

  return {
    change: change.label,
    files: change.files.length,
    features,
    pages: review,
    media: { ...media, retaken },
    dev: [...dev].map(([doc, by]) => ({ doc, features: [...new Set(by)] })).sort((a, b) => a.doc.localeCompare(b.doc)),
    regenerate,
    settings,
    docsChanged,
    changelog,
    internal: byFile.filter((f) => !f.features.length && f.internal).map((f) => f.file),
    unmatched: byFile.filter((f) => !f.features.length && !f.internal && !f.docs && !f.ignored).map((f) => f.file),
  }
}

/** The report as text, for people. */
export function formatReport(report) {
  const out = []
  const say = (line = '') => out.push(line)
  const list = (items, indent = '  ') => items.forEach((item) => say(`${indent}${item}`))
  const yes = (flag) => (flag ? 'yes' : 'no')

  say(`${report.files} changed file(s) in ${report.change}.`)
  say()
  if (!report.features.length) {
    say('Features: none. No feature\'s code or settings changed.')
  } else {
    say(`Features (${report.features.length}):`)
    list(report.features.map((f) => `${f.id.padEnd(26)} ${f.label}${f.files ? ` (${f.files} file${f.files === 1 ? '' : 's'})` : ''}${f.settings.length ? `; settings ${f.settings.join(', ')}` : ''}`))

    say()
    say(`Pages to review (${report.pages.length}), homes first; * = changed here too:`)
    list(
      report.pages.map((p) => {
        const media = [p.screenshots && `${p.screenshots} screenshot${p.screenshots === 1 ? '' : 's'}`, p.videos && `${p.videos} clip${p.videos === 1 ? '' : 's'}`].filter(Boolean).join(', ')
        return `${p.changed ? '*' : ' '} website/${p.page}.md${p.title ? ` (${p.title})` : ''}: ${p.features.join(', ')}${media ? `; ${media}` : ''}`
      }),
      ' ',
    )
  }

  const { media } = report
  const shots = media.mac.length + media.touch.length + media.clips.length + media.byHand.length
  if (shots) {
    say()
    say('Screenshots and clips on those pages. Retake what the change shows differently, from the repository root:')
    const group = (title, names, done, command) => {
      if (!names.length) return
      const left = names.filter((name) => !done.includes(name))
      say(`  ${title} (${names.length}${done.length ? `, ${done.length} changed here` : ''}):`)
      if (left.length) say(`    ${command} ${left.join(' ')}`)
      if (done.length) say(`    changed here: ${done.join(' ')}`)
    }
    group('Mac', media.mac, media.retaken.mac, `website/scripts/screenshots.sh ${MAC_APP}`)
    group('iPhone and iPad', media.touch, media.retaken.touch, 'website/scripts/screenshots-ios.sh')
    group('Clips', media.clips.map((c) => c.name), media.retaken.clips, 'website/scripts/videos.sh')
    if (media.clips.length) say(`    devices: ${media.clips.map((c) => `${c.name} (${c.devices.join(', ')})`).join('; ')}`)
    if (media.byHand.length) say(`  Made by hand, not by a script: ${media.byHand.join(', ')}`)
  }

  if (report.dev.length) {
    say()
    say(`Developer docs (${report.dev.length}):`)
    list(report.dev.map((d) => `${d.doc}: ${d.features.join(', ')}`))
  }

  if (report.regenerate.length) {
    say()
    say('Regenerate:')
    for (const r of report.regenerate) {
      say(`  ${r.run}`)
      say(`    for ${r.what}; changed: ${r.sources.map((s) => s.replace(/^.*\//, '')).join(', ')}`)
    }
  }
  const { added, removed, changed } = report.settings
  if (added.length + removed.length + changed.length) {
    say()
    say('Settings keys:')
    if (added.length) say(`  added:   ${added.join(', ')}`)
    if (removed.length) say(`  removed: ${removed.join(', ')} (each needs a SettingsMigration rule)`)
    if (changed.length) say(`  changed: ${changed.join(', ')}`)
  }

  const docs = report.docsChanged
  say()
  say('Docs changed here:')
  say(`  CHANGELOG.md: ${yes(docs.changelog)}${report.changelog ? ` (${report.changelog.leads.length} new or rewritten entries)` : ''}`)
  say(`  RELEASE-NOTES.md: ${yes(docs.releaseNotes)} (the short notes people read: only for a highlight or a fix people would notice)`)
  say(`  website/: ${docs.website} file(s)${docs.pages.length ? `, ${docs.pages.length} page(s)` : ''}`)
  say(`  README.md: ${yes(docs.readme)}; ROADMAP.md: ${yes(docs.roadmap)}`)
  if (docs.developer.length) say(`  Developer docs: ${docs.developer.join(', ')}`)

  if (report.changelog) {
    say()
    if (report.changelog.unnamed.length) {
      say(`Features with code changes that no new CHANGELOG.md entry names (${report.changelog.unnamed.length}):`)
      say(`  ${report.changelog.unnamed.join(', ')}`)
      say('  Add an entry when people can notice the change, or a pattern to the feature\'s changelog in website/scripts/features.mjs when one already says it.')
    } else if (report.features.some((f) => f.files)) {
      say('Every feature with code changes is named by a new CHANGELOG.md entry.')
    }
    const unmatchedLeads = report.changelog.leads.filter((l) => !l.features.length)
    if (unmatchedLeads.length) {
      say(`New entries that name no feature (${unmatchedLeads.length}):`)
      list(unmatchedLeads.map((l) => l.lead))
    }
  }

  if (report.internal.length) {
    say()
    say(`Internal, with no user docs (${report.internal.length}): ${report.internal.map((f) => f.replace(/^.*\//, '')).join(', ')}`)
  }
  if (report.unmatched.length) {
    say()
    say(`Files in no feature (${report.unmatched.length}). Check them by hand, and add each to a feature's code in website/scripts/features.mjs (or to INTERNAL or IGNORED):`)
    list(report.unmatched)
  }
  return out.join('\n')
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const args = process.argv.slice(2)
  try {
    const change = changeFrom(args)
    if (!change.files.length && !args.includes('--diff') && !args.includes('--range')) {
      console.log('Usage: npm run impact -- --diff | --range A..B | <files…> [--json]')
    } else {
      const report = impact(change)
      console.log(args.includes('--json') ? JSON.stringify(report, null, 2) : formatReport(report))
    }
  } catch (error) {
    // A report, never a gate: say what went wrong and carry on.
    console.error(`impact: ${error.message}`)
  }
}

