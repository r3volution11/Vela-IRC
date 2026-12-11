// docs:check's checks of the guide's devices (scripts/check-site.mjs):
//
// - Device names in the pages' sources: `devices:` and `alternatives:` in
//   frontmatter, `::: device …`, <Device …>, and `devices="…"` on
//   <Screenshot> and <DeviceVideo>. The build fails on most of these
//   already; <Device> with one good name and one misspelled doesn't.
// - Pictures and clips a page should have for a device it covers but
//   doesn't yet (<Screenshot> and <DeviceVideo> list them in the page, in
//   `data-missing-media`): warnings, or errors with --strict-media.
// - The pages that notes for other devices point to ("On iPhone, see …").

import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const WORDS = new Set(['mac', 'iphone', 'ipad', 'touch'])
const NAMES = { mac: 'Mac', iphone: 'iPhone', ipad: 'iPad' }

/** The words of a list as frontmatter or an attribute writes it: `[mac, ipad]`, `mac ipad`, `touch`. */
const words = (text) => text.replace(/[[\]'"]/g, ' ').split(/[\s,]+/).filter(Boolean)

/**
 * Problems with device names in one page's source, and warnings (the old
 * `deviceAlternative` name). Line numbers are the source's.
 */
export function lintDeviceSource(source, file) {
  const problems = []
  const warnings = []
  const lines = source.split('\n')
  const check = (list, line, what) => {
    for (const word of list) if (!WORDS.has(word)) problems.push(`${file}:${line}: "${word}" in ${what} isn't a device; use mac, iphone, ipad or touch`)
  }

  // Frontmatter: devices, alternatives' keys.
  const end = lines[0] === '---' ? lines.indexOf('---', 1) : -1
  for (let i = 1; i < end; i++) {
    const line = lines[i]
    let match
    if ((match = line.match(/^devices:\s*(.*)$/))) {
      let list = words(match[1])
      // A block list: `devices:` then `  - mac` lines.
      for (let j = i + 1; !match[1].trim() && j < end && /^\s+-\s*/.test(lines[j]); j++) list.push(...words(lines[j].replace(/^\s+-\s*/, '')))
      if (list.length === 0) problems.push(`${file}:${i + 1}: devices: is empty; leave it out for all three`)
      check(list, i + 1, 'devices:')
    } else if ((match = line.match(/^alternatives:\s*(.*)$/))) {
      const keys = []
      if (match[1].trim().startsWith('{')) {
        // alternatives: { iphone: { … }, ipad: { … } }
        let depth = 0
        let key = ''
        for (const c of match[1]) {
          if (c === '{') depth++
          else if (c === '}') depth--
          else if (depth === 1 && c === ':') keys.push(key.trim().replace(/^,/, '').trim()), (key = '')
          else if (depth === 1) key += c
          if (depth !== 1) key = ''
        }
      } else {
        // Its keys are the lines at the first one's indent; deeper ones are their text and link.
        const indent = lines[i + 1]?.match(/^(\s+)\S/)?.[1].length
        for (let j = i + 1; indent && j < end && /^\s+\S/.test(lines[j]); j++) {
          const key = lines[j].match(/^(\s+)([A-Za-z]+):/)
          if (key && key[1].length === indent) keys.push(key[2])
        }
      }
      check(keys, i + 1, 'alternatives:')
    } else if (/^deviceAlternative:/.test(line)) {
      warnings.push(`${file}:${i + 1}: deviceAlternative is the old name; write alternative: (or alternatives: for each device)`)
    }
  }

  // The page: blocks, inline words, pictures and clips.
  lines.forEach((line, index) => {
    const at = index + 1
    const block = line.match(/^\s*:::+\s*device\b(.*)$/)
    if (block) {
      const list = words(block[1])
      if (list.length === 0) problems.push(`${file}:${at}: a device block needs its devices, like "::: device mac"`)
      check(list, at, '::: device')
    }
    for (const [, attrs] of line.matchAll(/<Device((?:\s+[a-z][\w-]*)*)\s*>/g)) {
      const list = words(attrs)
      if (list.length === 0) problems.push(`${file}:${at}: <Device> needs its devices, like <Device mac> or <Device touch>`)
      check(list, at, '<Device>')
    }
    for (const [, tag] of line.matchAll(/<(?:Screenshot|DeviceVideo)\b([^>]*)>/g)) {
      const devices = tag.match(/\sdevices="([^"]*)"/)?.[1]
      if (devices !== undefined) check(words(devices), at, 'devices="…"')
    }
  })
  return { problems, warnings }
}

/** The media a built page would show a device it covers, but that isn't made yet. */
export function missingMedia(html) {
  return [...html.matchAll(/\sdata-missing-media="([^"]+)"/g)].flatMap(([, list]) => list.split(/\s+/).filter(Boolean))
}

/** "no iPhone screenshot /screenshots/ios/iphone-x.webp", "no iPad clip /videos/ipad-x.mp4". */
export function describeMissing(path) {
  const device = path.match(/\/(?:ios\/)?(mac|iphone|ipad)-[^/]*$/)?.[1]
  const name = device ? NAMES[device] : 'a device'
  if (path.startsWith('/videos/')) return path.endsWith('.mp4') ? `no ${name} clip ${path}` : `no poster for the ${name} clip, ${path}`
  return `no ${name} screenshot ${path}`
}

/** The links in a built page's notes for other devices ("On iPhone, see …"). */
export function noteLinks(html) {
  const links = []
  for (const [, note] of html.matchAll(/<p class="device-note"[^>]*>([\s\S]*?)<\/p>/g)) {
    for (const [, href] of note.matchAll(/<a [^>]*href="([^"]+)"/g)) links.push(href.replace(/&amp;/g, '&'))
  }
  return [...new Set(links)]
}

/** Why a site link doesn't lead anywhere in the build, or undefined when it does: a missing page or heading. */
export function brokenLink(dist, href) {
  if (/^https?:\/\//.test(href)) return undefined
  const [path, hash] = href.split('#')
  const clean = decodeURIComponent(path.replace(/\?.*$/, '')).replace(/^\//, '')
  const candidates = clean === '' || clean.endsWith('/') ? [`${clean}index.html`] : [`${clean}.html`, `${clean}/index.html`, clean]
  const file = candidates.map((candidate) => join(dist, candidate)).find((candidate) => existsSync(candidate) && candidate.endsWith('.html'))
  if (!file) return `${href} isn't a page`
  if (hash && !readFileSync(file, 'utf8').includes(`id="${hash}"`)) return `${href}: the page has no heading #${hash}`
  return undefined
}
