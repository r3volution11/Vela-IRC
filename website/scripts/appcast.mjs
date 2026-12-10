// Vela's update feed: website/public/appcast.xml, served at
// https://velairc.app/appcast.xml, which the app's updater (Sparkle) reads.
// scripts/release.sh --publish adds each release's item with this script;
// scripts/test-update.sh makes a local feed with it; check-site.mjs, the
// release preflight and the tests check feeds with it.
//
//   node website/scripts/appcast.mjs add <appcast.xml> --version 1.1.0 --build 2 \
//       --minimum-system 26.0 --length <bytes> --signature <EdDSA signature> \
//       --notes-file <release notes, Markdown> [--channel beta --number <N>] \
//       [--url <Vela.dmg's URL>] [--date <date>] [--repository-base <URL for relative links>]
//   node website/scripts/appcast.mjs check <appcast.xml> [--local]
//   node website/scripts/appcast.mjs can-add <appcast.xml> --version 1.7.0 --build 7 [--channel beta --number 2]
//   node website/scripts/appcast.mjs has <appcast.xml> --build 2
//   node website/scripts/appcast.mjs expect <appcast.xml> --build 7 --version 1.7.0 \
//       [--channel beta --number 2] [--length <bytes>] [--signature <EdDSA signature>] [--local]
//   node website/scripts/appcast.mjs show <appcast.xml> --build 7
//   node website/scripts/appcast.mjs offer <appcast.xml> --build <installed build> [--channel beta] [--system 26.0]
//   node website/scripts/appcast.mjs empty <appcast.xml>
//
// `add` puts the new item first and keeps every earlier one. Without --url
// the enclosure is the GitHub release asset,
// https://github.com/r3volution11/Vela-IRC/releases/download/<tag>/Vela.dmg,
// where the tag is v<version> (v1.6.1), or for a beta v<version>-beta.<N>
// (v1.7.0-beta.2). The release notes are the changelog section, as HTML in
// the item's description, so Sparkle's window shows them without loading
// anything (and the full changelog is a button away, in the browser).
//
// Channels: an item without <sparkle:channel> is a stable release, for
// everyone. A beta (--channel beta --number 2) is in the beta channel, which
// only apps that allow it (SPUUpdaterDelegate's allowedChannels(for:),
// Settings → Updates → Get Updates) see, and its version reads "1.7.0 Beta 2".
// Beta is the only channel Vela's updater knows (CHANNELS below).
//
// `check` exits 1 and lists the problems when the feed isn't well formed,
// an item is incomplete, or the items are out of order (checkAppcast says
// exactly which rules); --local allows enclosures that aren't GitHub release
// assets (scripts/test-update.sh's feeds). `can-add` exits 0 when `add`
// would take that release, and otherwise says why. `has` exits 0 when the
// feed has an item for that build. `expect` exits 0 when the item for that
// build is the release given (its version, channel and enclosure), and
// otherwise says what differs. `show` prints that item's fields as JSON.
// `offer` prints the item Sparkle would offer an app with that build in
// that channel ("1.7.0 Beta 2 (7)"), or exits 1 when it would offer none.
// `empty` writes a feed with no items.

import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

export const SITE = 'https://velairc.app'
export const REPOSITORY = 'https://github.com/r3volution11/Vela-IRC'
export const SPARKLE_NS = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
export const FULL_NOTES_URL = `${SITE}/changelog`

// ─── Channels and versions ───────────────────────────────────────────────

/**
 * The channels Vela's updater knows besides stable (Settings → Updates →
 * Get Updates). A stable release is in no channel and goes to everyone; a
 * release in a channel goes only to apps that allow that channel. `label`
 * is how its versions read ("1.7.0 Beta 2"); `rank` orders a version's
 * pre-releases by stage, lowest first (an alpha channel would be rank 0).
 * scripts/lib/release-channels.zsh has the same names for the release
 * scripts.
 */
export const CHANNELS = Object.freeze({
  beta: Object.freeze({ label: 'Beta', rank: 1 }),
})

const knownChannels = () => Object.keys(CHANNELS).join(', ')

/** Throws unless `channel` (with its `number`) is a channel Vela knows. */
function validateChannel(channel, number) {
  if (!CHANNELS[channel]) throw new Error(`unknown channel ${channel} (Vela's updater knows ${knownChannels()})`)
  if (!/^[1-9]\d*$/.test(String(number ?? ''))) throw new Error(`a ${channel} release needs its number (--number 1, 2, …), not ${number ?? 'none'}`)
}

/** The version people see: "1.6.1", or for a beta "1.7.0 Beta 2". */
export function displayVersion(version, channel, number) {
  if (!channel) return String(version)
  validateChannel(channel, number)
  return `${version} ${CHANNELS[channel].label} ${number}`
}

/** A release's git tag: "v1.6.1", or for a beta "v1.7.0-beta.2". */
export function releaseTag(version, channel, number) {
  if (!channel) return `v${version}`
  validateChannel(channel, number)
  return `v${version}-${channel}.${number}`
}

/** The enclosure URL of a release: its Vela.dmg on GitHub. */
export const releaseAssetURL = (version, channel, number) =>
  `${REPOSITORY}/releases/download/${releaseTag(version, channel, number)}/Vela.dmg`

/**
 * "1.7.0 Beta 2" → { version: '1.7.0', channel: 'beta', number: 2 };
 * "1.6.1" → { version: '1.6.1' }; "2.0" → { version: '2.0' } (a version
 * may leave out its patch number); anything else (an unknown label) → null.
 */
export function parseDisplayVersion(text) {
  const match = String(text ?? '').match(/^(\d+\.\d+(?:\.\d+)?)(?: ([A-Z][a-z]+) ([1-9]\d*))?$/)
  if (!match) return null
  const [, version, label, number] = match
  if (!label) return { version }
  const channel = Object.keys(CHANNELS).find((name) => CHANNELS[name].label === label)
  return channel ? { version, channel, number: Number(number) } : null
}

/**
 * Which release is newer by version: < 0 when `a` comes before `b`, 0 when
 * they're the same, > 0 after. Versions compare as numbers (1.10.0 is after
 * 1.9.0); a version's pre-releases come before it, by channel rank, then
 * number: 1.7.0 Beta 1 < 1.7.0 Beta 2 < 1.7.0 < 1.7.1 Beta 1.
 */
export function compareReleases(a, b) {
  // 2.0 is 2.0.0.
  const parts = (release) => [...release.version.split('.').map(Number), 0, 0].slice(0, 3)
  const [pa, pb] = [parts(a), parts(b)]
  for (let i = 0; i < 3; i++) if (pa[i] !== pb[i]) return pa[i] - pb[i]
  const stage = (release) => (release.channel ? [CHANNELS[release.channel]?.rank ?? -1, release.number] : [Infinity, 0])
  const [sa, sb] = [stage(a), stage(b)]
  if (sa[0] !== sb[0]) return sa[0] === Infinity ? 1 : sb[0] === Infinity ? -1 : sa[0] - sb[0]
  return sa[1] - sb[1]
}

// ─── Escaping ────────────────────────────────────────────────────────────

const escapeXML = (text) =>
  String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

/** HTML text, with the few tags the changelog may use (<kbd>, <br>) kept. */
const escapeHTMLText = (text) =>
  escapeXML(text).replace(/&lt;(\/?)(kbd|br)\s*(\/?)&gt;/g, '<$1$2$3>')

// ─── Release notes: Markdown → HTML ──────────────────────────────────────

/**
 * Resolves a changelog link: absolute URLs stay; `/guide/…` and `#anchor`
 * are the website's; anything else is a file in the repository.
 */
export function resolveLink(url, repositoryBase = `${REPOSITORY}/blob/main/`) {
  if (/^(https?:|mailto:)/i.test(url)) return url
  if (url.startsWith('/')) return SITE + url
  if (url.startsWith('#')) return FULL_NOTES_URL + url
  return repositoryBase + url.replace(/^\.\//, '')
}

/** Inline Markdown (code, bold, italics, links) → HTML. */
export function inlineHTML(text, repositoryBase) {
  // Code spans first, so nothing inside them is formatting.
  return text
    .split(/(`[^`]+`)/)
    .map((part, index) => {
      if (index % 2 === 1) return `<code>${escapeXML(part.slice(1, -1))}</code>`
      let html = escapeHTMLText(part)
      html = html.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, label, url) => `<a href="${escapeXML(resolveLink(url.replace(/&amp;/g, '&'), repositoryBase))}">${label}</a>`)
      html = html.replace(/\*\*([^*]+?)\*\*/g, '<strong>$1</strong>')
      html = html.replace(/(^|[^\w*])\*([^*\s][^*]*?)\*(?=[^\w*]|$)/g, '$1<em>$2</em>')
      html = html.replace(/(^|[^\w])_([^_\s][^_]*?)_(?=[^\w]|$)/g, '$1<em>$2</em>')
      return html
    })
    .join('')
}

/**
 * The changelog's Markdown (headings, paragraphs, nested bullet and
 * numbered lists, inline formatting) → HTML.
 */
export function markdownToHTML(markdown, { repositoryBase } = {}) {
  const inline = (text) => inlineHTML(text, repositoryBase)

  // Blocks: headings, paragraphs, and runs of list items (with their indent).
  const blocks = []
  let last = null // the block a wrapped line continues
  for (const raw of markdown.replace(/\r\n?/g, '\n').split('\n')) {
    const line = raw.replace(/\s+$/, '')
    if (!line.trim()) {
      if (last?.type === 'paragraph') last = null
      continue
    }
    const heading = line.match(/^(#{1,6})\s+(.*)$/)
    const listItem = line.match(/^(\s*)([-*+]|\d+[.)])\s+(.*)$/)
    if (heading) {
      blocks.push({ type: 'heading', level: heading[1].length, text: heading[2] })
      last = null
    } else if (listItem) {
      const item = { indent: listItem[1].replace(/\t/g, '    ').length, ordered: /^\d/.test(listItem[2]), lines: [listItem[3].trim()] }
      if (blocks.at(-1)?.type !== 'list') blocks.push({ type: 'list', items: [] })
      blocks.at(-1).items.push(item)
      last = item
    } else if (last && (last.lines || last.type === 'paragraph') && (/^\s/.test(raw) || last.type === 'paragraph')) {
      // A wrapped line of the open list item or paragraph.
      last.lines.push(line.trim())
    } else {
      last = { type: 'paragraph', lines: [line.trim()] }
      blocks.push(last)
    }
  }

  // A list from items[start], at its indent; deeper items nest in the item
  // before them. Returns the HTML and the index after the list.
  const list = (items, start) => {
    const { indent, ordered } = items[start]
    const tag = ordered ? 'ol' : 'ul'
    let html = `<${tag}>`
    let i = start
    while (i < items.length && items[i].indent >= indent) {
      if (items[i].indent === indent && items[i].ordered !== ordered) break
      html += `<li>${inline(items[i].lines.join(' '))}`
      i++
      while (i < items.length && items[i].indent > indent) {
        const [nested, next] = list(items, i)
        html += nested
        i = next
      }
      html += '</li>'
    }
    return [`${html}</${tag}>`, i]
  }

  const out = []
  for (const block of blocks) {
    if (block.type === 'heading') {
      const level = Math.min(6, block.level)
      out.push(`<h${level}>${inline(block.text)}</h${level}>`)
    } else if (block.type === 'paragraph') {
      out.push(`<p>${inline(block.lines.join(' '))}</p>`)
    } else {
      for (let i = 0; i < block.items.length; ) {
        const [html, next] = list(block.items, i)
        out.push(html)
        i = next
      }
    }
  }
  return out.join('\n')
}

/** The release notes Sparkle's window shows: styled for its web view. */
export function releaseNotesHTML(markdown, options = {}) {
  const style = [
    'body { margin: 0 4px; line-height: 1.45; }',
    'h3, h4 { margin: 1.1em 0 0.4em; }',
    'h3:first-child, h4:first-child { margin-top: 0.2em; }',
    'ul, ol { padding-left: 1.3em; margin: 0.3em 0; }',
    'li { margin: 0.25em 0; }',
    'code, kbd { font-family: ui-monospace, Menlo, monospace; font-size: 0.92em; }',
    'kbd { border: 1px solid rgba(127, 127, 127, 0.45); border-radius: 4px; padding: 0 4px; }',
  ].join(' ')
  return `<style>${style}</style>\n${markdownToHTML(markdown, options)}`
}

// ─── Items ───────────────────────────────────────────────────────────────

/** `new Date()` → "Thu, 20 Nov 2026 18:04:05 +0000" (RSS's date format). */
export function rfc822(date) {
  return date.toUTCString().replace('GMT', '+0000')
}

/**
 * One release's <item>.
 * @param {object} release
 * @param {string} release.version   "1.1.0" (CFBundleShortVersionString)
 * @param {string|number} release.build  "2" (CFBundleVersion)
 * @param {string} release.minimumSystemVersion  "26.0"
 * @param {string} release.url        the DMG's URL
 * @param {number|string} release.length  the DMG's size in bytes
 * @param {string} release.signature  its EdDSA signature (sign_update)
 * @param {string} release.notesHTML  the release notes
 * @param {Date} [release.date]
 * @param {string} [release.channel]  a channel of CHANNELS ("beta"); none for a stable release, for everyone
 * @param {number|string} [release.number]  with a channel: which one, 2 for "1.7.0 Beta 2"
 */
export function itemXML(release) {
  const date = release.date ?? new Date()
  if (String(release.notesHTML).includes(']]>')) throw new Error('release notes contain "]]>"')
  // "1.7.0 Beta 2" for a beta: the title and the version Sparkle's window shows.
  const shown = displayVersion(release.version, release.channel, release.number)
  const lines = [
    '    <item>',
    `      <title>Vela ${escapeXML(shown)}</title>`,
    `      <pubDate>${rfc822(date)}</pubDate>`,
    `      <sparkle:version>${escapeXML(release.build)}</sparkle:version>`,
    `      <sparkle:shortVersionString>${escapeXML(shown)}</sparkle:shortVersionString>`,
    `      <sparkle:minimumSystemVersion>${escapeXML(release.minimumSystemVersion)}</sparkle:minimumSystemVersion>`,
  ]
  if (release.channel) lines.push(`      <sparkle:channel>${escapeXML(release.channel)}</sparkle:channel>`)
  lines.push(
    `      <sparkle:fullReleaseNotesLink>${FULL_NOTES_URL}</sparkle:fullReleaseNotesLink>`,
    `      <description><![CDATA[${release.notesHTML}]]></description>`,
    `      <enclosure url="${escapeXML(release.url)}" length="${escapeXML(release.length)}" type="application/octet-stream" sparkle:edSignature="${escapeXML(release.signature)}"/>`,
    '    </item>',
  )
  return lines.join('\n')
}

/** A feed with no items yet. */
export function emptyAppcast() {
  return `<?xml version="1.0" encoding="utf-8"?>
<!--
  Vela's update feed, read by the app's updater (Sparkle) at
  https://velairc.app/appcast.xml. Don't edit it by hand: scripts/release.sh
  adds each release's item with website/scripts/appcast.mjs (newest first),
  and docs/RELEASING.md, "Updates", explains it.
-->
<rss version="2.0" xmlns:sparkle="${SPARKLE_NS}">
  <channel>
    <title>Vela</title>
    <link>${SITE}</link>
    <description>New versions of Vela, the IRC client for macOS.</description>
    <language>en</language>
  </channel>
</rss>
`
}

/** The parts of each item that matter for checking and ordering. */
export function parseItems(xml) {
  const items = []
  for (const match of stripCDATA(xml).matchAll(/<item>([\s\S]*?)<\/item>/g)) {
    const body = match[1]
    const field = (name) => body.match(new RegExp(`<${name}>([^<]*)</${name}>`))?.[1]
    const enclosure = body.match(/<enclosure\s([^>]*)\/?>/)?.[1] ?? ''
    const attribute = (name) => enclosure.match(new RegExp(`${name}="([^"]*)"`))?.[1]
    items.push({
      title: field('title'),
      pubDate: field('pubDate'),
      build: field('sparkle:version'),
      version: field('sparkle:shortVersionString'),
      minimumSystemVersion: field('sparkle:minimumSystemVersion'),
      channel: field('sparkle:channel'),
      hasDescription: /<description>/.test(body),
      url: attribute('url')?.replace(/&amp;/g, '&'),
      length: attribute('length'),
      type: attribute('type'),
      signature: attribute('sparkle:edSignature'),
    })
  }
  return items
}

/** `xml` with each CDATA section's contents removed (so markup in release notes isn't read as the feed's). */
const stripCDATA = (xml) => xml.replace(/<!\[CDATA\[[\s\S]*?\]\]>/g, '<![CDATA[]]>')

/**
 * Adds `release`'s item to the feed `xml`, before every earlier one.
 * Refuses a build number or a version ("1.7.0 Beta 2") the feed already
 * has; checkAppcast catches the rest, such as a build that isn't the
 * newest.
 */
export function addItem(xml, release) {
  const items = parseItems(xml)
  const shown = displayVersion(release.version, release.channel, release.number)
  if (items.some((item) => item.build === String(release.build))) {
    throw new Error(`the feed already has build ${release.build}`)
  }
  if (items.some((item) => item.version === shown)) {
    throw new Error(`the feed already has version ${shown}`)
  }
  const item = itemXML(release)
  const first = xml.search(/^\s*<item>/m)
  if (first >= 0) return `${xml.slice(0, first)}${item}\n${xml.slice(first)}`
  const end = xml.lastIndexOf('  </channel>')
  if (end < 0) throw new Error('the feed has no </channel>')
  return `${xml.slice(0, end)}${item}\n${xml.slice(end)}`
}

// ─── Checking ────────────────────────────────────────────────────────────

/** Problems with the feed's XML itself: unbalanced or misnested tags. */
export function wellFormednessProblems(xml) {
  const problems = []
  if (!xml.startsWith('<?xml ')) problems.push('it doesn\'t start with an XML declaration')
  const text = xml.replace(/<!\[CDATA\[[\s\S]*?\]\]>/g, '').replace(/<!--[\s\S]*?-->/g, '').replace(/<\?[\s\S]*?\?>/g, '')
  if (/<!\[CDATA\[|<!--/.test(text)) problems.push('a CDATA section or comment isn\'t closed')
  const stack = []
  for (const [tag, closing, name, attributes, selfClosing] of text.matchAll(/<(\/?)([A-Za-z_][\w:.-]*)([^<>]*?)(\/?)>/g)) {
    if ((attributes.match(/"/g) ?? []).length % 2) problems.push(`an attribute isn't closed in ${tag}`)
    if (closing) {
      const open = stack.pop()
      if (open !== name) problems.push(`</${name}> closes <${open ?? 'nothing'}>`)
    } else if (!selfClosing) {
      stack.push(name)
    }
  }
  if (stack.length) problems.push(`unclosed: ${stack.map((name) => `<${name}>`).join(', ')}`)
  if (/&(?!(amp|lt|gt|quot|apos|#\d+|#x[\da-fA-F]+);)/.test(text)) problems.push('a bare & (write &amp;)')
  return problems
}

/**
 * Everything wrong with a feed: its XML, each item's fields, and the
 * order of the items. `local` allows enclosures that aren't GitHub release
 * assets.
 *
 * The rules for the items, which Sparkle relies on (it offers the item
 * with the highest build number among those the app's channels allow,
 * whatever its version):
 *
 * 1. Every build number (<sparkle:version>) is a whole number, no build is
 *    in the feed twice, and the items are newest first: build numbers
 *    strictly fall from the first item to the last, across every channel.
 * 2. A stable item has no <sparkle:channel> and a version like "1.7.0".
 *    A beta has <sparkle:channel>beta</sparkle:channel> and a version like
 *    "1.7.0 Beta 2". There's no other channel. Its title is "Vela " and
 *    the version, and its enclosure is the Vela.dmg of the release's tag
 *    (v1.7.0, v1.7.0-beta.2). No version is in the feed twice.
 * 3. Nothing released after a stable release is that version or older:
 *    every item with a higher build than stable X is a newer version, or a
 *    beta of a newer version. So a stable item never sits below (has a
 *    lower build than) a beta of the same version: 1.7.0 must have a higher
 *    build than every 1.7.0 Beta. Otherwise Sparkle would offer the older
 *    release as an update to X.
 * 4. A beta released after another beta is a later beta of the same
 *    version (Beta 3 after Beta 2) or a beta of a newer version. A stable
 *    release may follow any beta: that version's final release, a newer
 *    one, or a fix to an older version that ships while a beta is out.
 */
export function checkAppcast(xml, { local = false } = {}) {
  const problems = wellFormednessProblems(xml)
  if (!xml.includes(`xmlns:sparkle="${SPARKLE_NS}"`)) problems.push("the <rss> element doesn't declare Sparkle's namespace")
  if ((xml.match(/<channel>/g) ?? []).length !== 1) problems.push('there must be exactly one <channel>')
  const items = parseItems(xml)
  const builds = new Set()
  const versions = new Set()
  const name = (item) => `item ${item.version ?? '?'} (${item.build ?? '?'})`
  const problemWith = (item, message) => problems.push(`${name(item)}: ${message}`)
  let previous
  for (const item of items) {
    const problem = (message) => problemWith(item, message)
    if (!/^\d+$/.test(item.build ?? '')) problem('<sparkle:version> must be the build number')
    else if (builds.has(item.build)) problem('its build number is in the feed twice')
    builds.add(item.build)
    const release = parseDisplayVersion(item.version)
    if (!release) {
      problem(`<sparkle:shortVersionString> must be <major>.<minor> or <major>.<minor>.<patch>, and for a pre-release its channel and number ("1.7.0 ${CHANNELS.beta.label} 2")`)
    } else {
      if (versions.has(item.version)) problem(`version ${item.version} is in the feed twice`)
      versions.add(item.version)
      if (item.channel !== undefined && !CHANNELS[item.channel]) {
        problem(`<sparkle:channel>${item.channel}</sparkle:channel> isn't a channel Vela's updater knows (${knownChannels()})`)
      } else if (item.channel !== release.channel) {
        problem(release.channel
          ? `a ${CHANNELS[release.channel].label.toLowerCase()} must be in the ${release.channel} channel (<sparkle:channel>${release.channel}</sparkle:channel>), or everyone is offered it`
          : `it's in the ${item.channel} channel, so its version must say which ${CHANNELS[item.channel].label.toLowerCase()} it is ("${item.version} ${CHANNELS[item.channel].label} 1")`)
      }
      if (item.title && item.title !== `Vela ${item.version}`) problem(`its <title> must be "Vela ${item.version}"`)
      const url = releaseAssetURL(release.version, release.channel, release.number)
      if (!local && item.url !== url) problem(`the enclosure must be ${url}`)
    }
    if (!/^\d+\.\d+(\.\d+)?$/.test(item.minimumSystemVersion ?? '')) problem('it needs <sparkle:minimumSystemVersion>')
    if (!item.pubDate || Number.isNaN(Date.parse(item.pubDate))) problem('it needs a <pubDate>')
    if (!item.title) problem('it needs a <title>')
    if (!item.hasDescription) problem('it needs release notes (<description>)')
    if (!/^\d+$/.test(item.length ?? '') || Number(item.length) <= 0) problem('the enclosure needs its length in bytes')
    if (!/^[A-Za-z0-9+/]{86}==$/.test(item.signature ?? '')) problem('the enclosure needs an EdDSA signature (sparkle:edSignature, from sign_update)')
    if (item.type !== 'application/octet-stream') problem('the enclosure\'s type must be application/octet-stream')
    if (local && !/^https?:\/\//.test(item.url ?? '')) problem('the enclosure needs a URL')
    if (previous && /^\d+$/.test(item.build ?? '') && Number(item.build) > Number(previous.build)) {
      problem(`items must be newest first, across channels: its build is higher than ${previous.version ?? '?'} (${previous.build}), the item above it`)
    }
    previous = item
  }

  // Rules 3 and 4: each item against every older one (a lower build).
  const ordered = items
    .map((item) => ({ item, release: parseDisplayVersion(item.version), build: Number(item.build) }))
    .filter(({ item, release }) => release && /^\d+$/.test(item.build ?? '') && (item.channel === undefined || CHANNELS[item.channel]))
  for (const later of ordered) {
    // (The same version twice is reported above.)
    const earlier = ordered.find(({ build, release }) =>
      build < later.build && compareReleases(later.release, release) < 0 && (!release.channel || later.release.channel))
    if (!earlier) continue
    const [laterVersion, earlierVersion] = [later.item.version, earlier.item.version]
    if (!earlier.release.channel && later.release.channel && later.release.version === earlier.release.version) {
      problemWith(later.item, `it has a higher build than ${earlierVersion} (${earlier.item.build}), which is already out: a beta goes before its version's stable release, which needs the higher build`)
    } else if (!earlier.release.channel) {
      problemWith(later.item, `it has a higher build than ${earlierVersion} (${earlier.item.build}) but isn't a newer version, so Sparkle would offer it to ${earlierVersion} as an update`)
    } else {
      problemWith(later.item, `it has a higher build than ${earlierVersion} (${earlier.item.build}) but isn't a later beta: betas go up in number, or to a newer version`)
    }
  }
  return problems
}

/**
 * The item Sparkle would offer an app with build `build` that allows
 * `channels` (besides stable items, which every app gets): the highest
 * build above `build` among them, leaving out items that need a newer macOS
 * than `system` (when given). Undefined when there's none.
 */
export function offeredItem(xml, { build, channels = [], system } = {}) {
  const newer = (a, b) => a.split('.').map(Number).reduce((result, part, i) => result || part - (Number(b.split('.')[i]) || 0), 0) > 0
  return parseItems(xml)
    .filter((item) => item.channel === undefined || channels.includes(item.channel))
    .filter((item) => Number(item.build) > Number(build))
    .filter((item) => !system || !item.minimumSystemVersion || !newer(item.minimumSystemVersion, system))
    .sort((a, b) => Number(b.build) - Number(a.build))[0]
}

/**
 * How the feed's item for `expected.build` differs from the release
 * expected (its version, channel and number, and optionally its enclosure's
 * length and signature): a list of problems, empty when it matches.
 */
export function itemProblems(xml, expected, { local = false } = {}) {
  const item = parseItems(xml).find((candidate) => candidate.build === String(expected.build))
  if (!item) return [`it has no item for build ${expected.build}`]
  const problems = []
  const shown = displayVersion(expected.version, expected.channel, expected.number)
  if (item.version !== shown) problems.push(`build ${expected.build} is version ${item.version ?? '?'}, expected ${shown}`)
  if (item.channel !== expected.channel) {
    problems.push(`build ${expected.build} is in ${item.channel ? `the ${item.channel} channel` : 'no channel (stable)'}, expected ${expected.channel ? `the ${expected.channel} channel` : 'no channel (stable)'}`)
  }
  const url = releaseAssetURL(expected.version, expected.channel, expected.number)
  if (!local && item.url !== url) problems.push(`build ${expected.build}'s enclosure is ${item.url ?? 'missing'}, expected ${url}`)
  if (expected.length !== undefined && item.length !== String(expected.length)) problems.push(`build ${expected.build}'s length is ${item.length ?? 'missing'}, expected ${expected.length}`)
  if (expected.signature !== undefined && item.signature !== expected.signature) problems.push(`build ${expected.build}'s signature isn't the one expected`)
  return problems
}

// ─── Command line ────────────────────────────────────────────────────────

function options(args) {
  const result = { _: [] }
  for (let i = 0; i < args.length; i++) {
    const arg = args[i]
    if (arg.startsWith('--')) {
      const name = arg.slice(2)
      if (name === 'local') result.local = true
      else if (i + 1 < args.length) result[name] = args[++i]
      else throw new Error(`${arg} needs a value`)
    } else {
      result._.push(arg)
    }
  }
  return result
}

/**
 * --version, --channel and --number as a release's identity, checked:
 * { version, channel, number } (channel and number only for a pre-release).
 */
function releaseIdentity(command, opts) {
  if (!/^\d+\.\d+(?:\.\d+)?$/.test(opts.version ?? '')) throw new Error(`${command} needs --version <major>.<minor> or <major>.<minor>.<patch>`)
  if (opts.number !== undefined && !opts.channel) throw new Error('--number goes with --channel')
  if (!opts.channel) return { version: opts.version }
  validateChannel(opts.channel, opts.number)
  return { version: opts.version, channel: opts.channel, number: Number(opts.number) }
}

function main(argv) {
  const [command, ...rest] = argv
  const opts = options(rest)
  const file = opts._[0]
  if (!file) throw new Error('usage: appcast.mjs add|check|can-add|has|expect|show|offer|empty <appcast.xml> […]')
  if (command === 'empty') {
    writeFileSync(file, emptyAppcast())
    return 0
  }
  if (command === 'check') {
    const problems = checkAppcast(readFileSync(file, 'utf8'), { local: opts.local })
    for (const problem of problems) console.error(`${file}: ${problem}`)
    return problems.length ? 1 : 0
  }
  if (command === 'has') {
    return parseItems(readFileSync(file, 'utf8')).some((item) => item.build === String(opts.build)) ? 0 : 1
  }
  if (command === 'show') {
    const item = parseItems(readFileSync(file, 'utf8')).find((candidate) => candidate.build === String(opts.build))
    if (!item) return 1
    console.log(JSON.stringify(item, null, 2))
    return 0
  }
  if (command === 'offer') {
    if (!/^\d+$/.test(opts.build ?? '')) throw new Error('offer needs --build <the installed build>')
    if (opts.channel && !CHANNELS[opts.channel]) throw new Error(`unknown channel ${opts.channel} (Vela's updater knows ${knownChannels()})`)
    const item = offeredItem(readFileSync(file, 'utf8'), { build: opts.build, channels: opts.channel ? [opts.channel] : [], system: opts.system })
    if (!item) return 1
    console.log(`${item.version} (${item.build})`)
    return 0
  }
  if (command === 'expect') {
    if (!/^\d+$/.test(opts.build ?? '')) throw new Error('expect needs --build')
    const problems = itemProblems(readFileSync(file, 'utf8'), {
      ...releaseIdentity(command, opts),
      build: opts.build,
      length: opts.length,
      signature: opts.signature,
    }, { local: opts.local })
    for (const problem of problems) console.error(`${file}: ${problem}`)
    return problems.length ? 1 : 0
  }
  if (command === 'can-add') {
    // The release with stand-ins for what doesn't matter to whether it fits.
    if (!/^\d+$/.test(opts.build ?? '')) throw new Error('can-add needs --build')
    const identity = releaseIdentity(command, opts)
    const xml = readFileSync(file, 'utf8')
    let added
    try {
      added = addItem(xml, {
        ...identity,
        build: opts.build,
        minimumSystemVersion: '26.0',
        url: releaseAssetURL(identity.version, identity.channel, identity.number),
        length: 1,
        signature: `${'A'.repeat(86)}==`,
        notesHTML: '',
      })
    } catch (error) {
      console.error(`${file}: ${error.message}`)
      return 1
    }
    const problems = checkAppcast(added, { local: opts.local })
    for (const problem of problems) console.error(`${file}: ${problem}`)
    return problems.length ? 1 : 0
  }
  if (command !== 'add') throw new Error(`unknown command ${command}`)
  for (const name of ['version', 'build', 'minimum-system', 'length', 'signature', 'notes-file']) {
    if (!opts[name]) throw new Error(`add needs --${name}`)
  }
  const identity = releaseIdentity(command, opts)
  const assetURL = releaseAssetURL(identity.version, identity.channel, identity.number)
  const tag = releaseTag(identity.version, identity.channel, identity.number)
  const notes = readFileSync(opts['notes-file'], 'utf8')
  const xml = addItem(readFileSync(file, 'utf8'), {
    ...identity,
    build: opts.build,
    minimumSystemVersion: opts['minimum-system'],
    url: opts.url ?? assetURL,
    length: opts.length,
    signature: opts.signature,
    notesHTML: releaseNotesHTML(notes, { repositoryBase: opts['repository-base'] ?? `${REPOSITORY}/blob/${tag}/` }),
    date: opts.date ? new Date(opts.date) : new Date(),
  })
  const problems = checkAppcast(xml, { local: Boolean(opts.url && opts.url !== assetURL) })
  if (problems.length) throw new Error(`the new feed has problems:\n  ${problems.join('\n  ')}`)
  writeFileSync(file, xml)
  const shown = displayVersion(identity.version, identity.channel, identity.number)
  console.log(`${file}: added Vela ${shown} (${opts.build})${identity.channel ? ` to the ${identity.channel} channel` : ''}`)
  return 0
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    process.exit(main(process.argv.slice(2)))
  } catch (error) {
    console.error(`appcast: ${error.message}`)
    process.exit(2)
  }
}
