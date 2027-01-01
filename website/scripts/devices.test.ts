// Checks the rules behind "Showing Steps For" (theme/deviceRules.ts), the
// head scripts that pick a device before the page paints (devices.mts),
// reading media files (media.mjs) and docs:check's device checks
// (device-checks.mjs).
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { runInNewContext } from 'node:vm'
import { fileURLToPath } from 'node:url'
import { createMarkdownRenderer } from 'vitepress'
import {
  clipName,
  deviceFromSearch,
  devicePhrase,
  missingReason,
  pageCoverage,
  pageNotes,
  parseDevices,
  screenshotVariants,
  shownDevice,
  touchShot,
  videoVariants,
  withoutDeviceParam,
} from '../.vitepress/theme/deviceRules.ts'
import { DEVICE_HEAD_SCRIPT, deviceBlocks, pageDeviceHead } from '../.vitepress/devices.mts'
import { clipProblems, imageSize, mp4Info } from './media.mjs'
import { brokenLink, describeMissing, lintDeviceSource, missingMedia, noteLinks } from './device-checks.mjs'

// ─── Devices and pages ───────────────────────────────────────────────────

test('device words: touch is iPhone and iPad, in the site order, and typos throw', () => {
  assert.deepEqual(parseDevices(['touch'], 'x'), ['iphone', 'ipad'])
  assert.deepEqual(parseDevices(['ipad', 'mac'], 'x'), ['mac', 'ipad'])
  assert.deepEqual(parseDevices('iphone, mac', 'x'), ['mac', 'iphone'])
  assert.throws(() => parseDevices(['iphnoe'], 'guide/x.md'), /"iphnoe" isn't a device/)
  assert.throws(() => parseDevices([], 'x'), /no devices/)
  assert.equal(devicePhrase(['mac']), 'the Mac')
  assert.equal(devicePhrase(['iphone', 'ipad']), 'iPhone and iPad')
  assert.equal(devicePhrase(['mac', 'iphone', 'ipad']), 'the Mac, iPhone and iPad')
})

test('a page covers every device unless it says otherwise', () => {
  assert.deepEqual(pageCoverage({}), { devices: ['mac', 'iphone', 'ipad'], missing: [], alternatives: {} })
  assert.deepEqual(pageCoverage({ devices: ['touch'] }).missing, ['mac'])
})

test('alternatives: one for every missing device, one each, touch for both, and the old name', () => {
  const siri = { text: 'Siri & Shortcuts', link: '/guide/siri-shortcuts' }
  const install = { text: 'Install', link: '/guide/install#iphone-and-ipad' }
  assert.deepEqual(pageCoverage({ devices: ['mac'], alternative: siri }).alternatives, { iphone: siri, ipad: siri })
  assert.deepEqual(pageCoverage({ devices: ['mac'], deviceAlternative: siri }).alternatives, { iphone: siri, ipad: siri })
  assert.deepEqual(pageCoverage({ devices: ['mac'], alternatives: { iphone: siri, ipad: install } }).alternatives, { iphone: siri, ipad: install })
  assert.deepEqual(pageCoverage({ devices: ['mac'], alternatives: { touch: siri } }).alternatives, { iphone: siri, ipad: siri })
  // Each device's own wins over the shared one.
  assert.deepEqual(pageCoverage({ devices: ['mac'], alternative: siri, alternatives: { ipad: install } }).alternatives, { iphone: siri, ipad: install })
  // A missing alternative is fine.
  assert.deepEqual(pageCoverage({ devices: ['mac'], alternatives: { iphone: siri } }).alternatives, { iphone: siri })
})

test('alternatives that make no sense fail the build', () => {
  const siri = { text: 'Siri', link: '/guide/siri-shortcuts' }
  assert.throws(() => pageCoverage({ devices: ['mac'], alternatives: { iphnoe: siri } }, 'p.md'), /"iphnoe" isn't a device/)
  assert.throws(() => pageCoverage({ devices: ['mac'], alternatives: { mac: siri } }, 'p.md'), /which the page covers/)
  assert.throws(() => pageCoverage({ devices: ['mac'], alternative: { text: 'Siri' } }, 'p.md'), /needs \{ text/)
  assert.throws(() => pageCoverage({ devices: ['mac'], alternative: { text: 'Siri', link: 'guide/siri' } }, 'p.md'), /starts with \//)
  assert.throws(() => pageCoverage({ devices: ['macbook'] }, 'p.md'), /"macbook" isn't a device/)
})

test('the page shows the visitor’s device when it covers it, else its first', () => {
  assert.equal(shownDevice('iphone', ['mac', 'iphone', 'ipad']), 'iphone')
  assert.equal(shownDevice('iphone', ['mac']), 'mac')
  assert.equal(shownDevice('mac', ['iphone', 'ipad']), 'iphone')
  assert.equal(shownDevice(null, ['mac']), null)
})

test('a link’s ?device= and the address without it', () => {
  assert.equal(deviceFromSearch('?device=ipad'), 'ipad')
  assert.equal(deviceFromSearch('?device=iPhone'), 'iphone')
  assert.equal(deviceFromSearch('?device=android'), null)
  assert.equal(deviceFromSearch('?q=1'), undefined)
  assert.equal(withoutDeviceParam('/guide/x', '?device=ipad', '#tabs'), '/guide/x#tabs')
  assert.equal(withoutDeviceParam('/guide/x', '?a=1&device=ipad&b=2', ''), '/guide/x?a=1&b=2')
})

test('notes for visitors on devices a page doesn’t cover', () => {
  const siri = { text: 'Siri & Shortcuts', link: '/guide/siri-shortcuts' }
  const notes = pageNotes(pageCoverage({ devices: ['mac'], alternative: siri }))
  assert.deepEqual(notes, [
    { for: 'iphone ipad', about: 'This page is about the Mac.', links: [{ lead: 'On iPhone and iPad, see', alternative: siri }] },
    { for: 'none', about: 'This page is about the Mac.', links: [{ lead: 'On iPhone and iPad, see', alternative: siri }] },
  ])
  const install = { text: 'Install', link: '/guide/install' }
  const split = pageNotes(pageCoverage({ devices: ['mac'], alternatives: { iphone: siri, ipad: install } }))
  assert.deepEqual(split.map((note) => note.for), ['iphone', 'ipad', 'none'])
  assert.deepEqual(split[2].links.map((link) => link.lead), ['On iPhone, see', 'On iPad, see'])
  assert.deepEqual(pageNotes(pageCoverage({ devices: ['mac'] }))[0], { for: 'iphone ipad', about: 'This page is about the Mac.', links: [] })
  assert.deepEqual(pageNotes(pageCoverage({})), [])
})

test('why a device is off in Showing Steps For', () => {
  const siri = { text: 'Siri & Shortcuts', link: '/guide/siri-shortcuts' }
  const coverage = pageCoverage({ devices: ['mac'], alternatives: { iphone: siri } })
  assert.deepEqual(missingReason('Alfred & Raycast', 'iphone', coverage), {
    text: "Alfred & Raycast has no iPhone instructions: it's about the Mac.",
    lead: 'On iPhone, see',
    alternative: siri,
  })
  assert.deepEqual(missingReason('Alfred & Raycast', 'ipad', coverage), { text: "Alfred & Raycast has no iPad instructions: it's about the Mac." })
  assert.equal(missingReason('Getting Around', 'mac', pageCoverage({ devices: ['touch'] })).text, "Getting Around has no Mac instructions: it's about iPhone and iPad.")
})

// ─── Screenshots and clips ───────────────────────────────────────────────

test('a Mac screenshot’s iPhone and iPad versions, by name', () => {
  assert.equal(touchShot('/screenshots/settings-dock.webp', 'iphone'), '/screenshots/ios/iphone-settings-dock.webp')
  assert.equal(touchShot('/screenshots/app-icons-light.webp', 'ipad'), '/screenshots/ios/ipad-app-icons-light.webp')
  assert.equal(touchShot('/screenshots/a/b.webp', 'ipad'), '/screenshots/ios/ipad-a-b.webp')
})

test('screenshot versions: each device its own, the Mac’s standing in for a missing one', () => {
  const files = new Set(['/screenshots/ios/iphone-x.webp', '/screenshots/ios/ipad-x.webp', '/screenshots/ios/iphone-x-light.webp'])
  const has = (path: string) => files.has(path)
  const all = ['mac', 'iphone', 'ipad'] as const

  const full = screenshotVariants({ src: '/screenshots/x.webp', covered: all, has })
  assert.deepEqual(full.variants.map((v) => [v.device, v.src, v.devices]), [
    ['mac', '/screenshots/x.webp', ['mac']],
    ['iphone', '/screenshots/ios/iphone-x.webp', ['iphone']],
    ['ipad', '/screenshots/ios/ipad-x.webp', ['ipad']],
  ])
  assert.deepEqual(full.missing, [])

  // The light picture follows; a missing light one keeps the dark one and is listed.
  const light = screenshotVariants({ src: '/screenshots/x.webp', light: '/screenshots/x-light.webp', covered: all, has })
  assert.equal(light.variants[1].light, '/screenshots/ios/iphone-x-light.webp')
  assert.equal(light.variants[2].light, undefined)
  assert.deepEqual(light.missing, ['/screenshots/ios/ipad-x-light.webp'])

  // No iPad picture: the Mac's shows on iPad too, and docs:check hears of it.
  const noIpad = screenshotVariants({ src: '/screenshots/y.webp', covered: all, has: (p) => p === '/screenshots/ios/iphone-y.webp' })
  assert.deepEqual(noIpad.variants.map((v) => [v.device, v.devices, v.fallbackFor]), [
    ['mac', ['mac', 'ipad'], ['ipad']],
    ['iphone', ['iphone'], []],
  ])
  assert.deepEqual(noIpad.missing, ['/screenshots/ios/ipad-y.webp'])

  // A Mac-only page or screen never looks for the others.
  assert.deepEqual(screenshotVariants({ src: '/screenshots/z.webp', covered: ['mac'], has }).variants.map((v) => v.device), ['mac'])
  const macScreen = screenshotVariants({ src: '/screenshots/z.webp', covered: all, only: ['mac'], has })
  assert.deepEqual(macScreen.variants.map((v) => [v.device, v.devices]), [['mac', ['mac']]])
  assert.deepEqual(macScreen.missing, [])

  // A touch-only page: the Mac's picture only stands in.
  const touch = screenshotVariants({ src: '/screenshots/x.webp', covered: ['iphone', 'ipad'], has })
  assert.deepEqual(touch.variants.map((v) => v.device), ['iphone', 'ipad'])
})

test('clips: one per covered device that has its file', () => {
  const files = new Set(['/videos/mac-tabs.mp4', '/videos/mac-tabs.webp', '/videos/iphone-tabs.mp4'])
  const clips = videoVariants({ name: 'tabs', covered: ['mac', 'iphone', 'ipad'], has: (p) => files.has(p) })
  assert.deepEqual(clips.variants, [
    { device: 'mac', src: '/videos/mac-tabs.mp4', poster: '/videos/mac-tabs.webp' },
    { device: 'iphone', src: '/videos/iphone-tabs.mp4', poster: undefined },
  ])
  assert.deepEqual(clips.missing, ['/videos/iphone-tabs.webp', '/videos/ipad-tabs.mp4'])
  assert.deepEqual(videoVariants({ name: 'tabs', covered: ['mac', 'iphone', 'ipad'], only: ['mac'], has: (p) => files.has(p) }).missing, [])
  assert.equal(clipName('quick-connect'), 'Quick Connect')
  assert.equal(clipName('image-viewer'), 'Image Viewer')
})

// ─── Markdown ────────────────────────────────────────────────────────────

test('device blocks: labeled, and their pictures and clips take their devices', async () => {
  const md = await createMarkdownRenderer(fileURLToPath(new URL('..', import.meta.url)), { config: (md) => md.use(deviceBlocks) })
  const env: { relativePath: string; frontmatter: Record<string, unknown> } = { relativePath: 'x.md', frontmatter: {} }
  const html = md.render(
    [
      '::: device mac',
      'Click **Join**.',
      '',
      '<Screenshot src="/screenshots/x.webp" alt="x" />',
      ':::',
      '',
      '<Screenshot src="/screenshots/y.webp" alt="y" />',
      '',
      '<Screenshot src="/screenshots/z.webp" devices="ipad" alt="z" />',
      '',
      '::: device touch',
      '<DeviceVideo name="tabs" alt="t" />',
      ':::',
    ].join('\n'),
    env,
  )
  assert.match(html, /<div class="device-only device-block" data-devices="mac"><p class="device-label">On the Mac<\/p>/)
  assert.match(html, /<Screenshot devices="mac" src="\/screenshots\/x.webp"/)
  assert.match(html, /<Screenshot src="\/screenshots\/y.webp"/)
  assert.match(html, /<Screenshot src="\/screenshots\/z.webp" devices="ipad"/)
  assert.match(html, /<DeviceVideo devices="iphone ipad" name="tabs"/)
  assert.equal(env.frontmatter.deviceContent, true)
  assert.throws(() => md.render('::: device iphnoe\nx\n:::\n', { relativePath: 'y.md' }), /"iphnoe" isn't a device/)
})

test('a space at either end of <Device> words stays, outside the tag', async () => {
  const md = await createMarkdownRenderer(fileURLToPath(new URL('..', import.meta.url)), { config: (md) => md.use(deviceBlocks), component: { inlineTags: ['Device'] } })
  const render = (source: string) => md.render(source, { relativePath: 'x.md', frontmatter: {} })
  // Vue would drop these spaces inside the tag: "itself.Back".
  assert.match(render('itself.<Device touch> **Back** there.</Device>'), /itself\. <Device touch><strong>Back<\/strong> there\.<\/Device>/)
  assert.match(render('in<Device mac> **View** </Device>the menu'), /in <Device mac><strong>View<\/strong><\/Device> the menu/)
  // Words keep their own spaces, which Vue leaves alone.
  assert.match(render('it.<Device mac> Vela starts.</Device>'), /it\.<Device mac> Vela starts\.<\/Device>/)
})

// ─── Head scripts ────────────────────────────────────────────────────────

/** Runs the head scripts in a pretend browser: what <html> ends up with, the stored choice and the address. */
function head(options: { ua?: string; touch?: number; stored?: string | null; search?: string; set?: Record<string, string>; page?: string[]; blocked?: boolean }) {
  const dataset: Record<string, string> = { ...(options.set ?? {}) }
  const storage = new Map<string, string>(options.stored ? [['vela-device', options.stored]] : [])
  const location = { pathname: '/guide/x', search: options.search ?? '', hash: '#top' }
  let address = `${location.pathname}${location.search}${location.hash}`
  const context = {
    document: { documentElement: { dataset } },
    localStorage: {
      getItem: (key: string) => {
        if (options.blocked) throw new Error('blocked')
        return storage.get(key) ?? null
      },
      setItem: (key: string, value: string) => {
        if (options.blocked) throw new Error('blocked')
        storage.set(key, value)
      },
    },
    navigator: { userAgent: options.ua ?? '', maxTouchPoints: options.touch ?? 0 },
    location,
    history: { state: null, replaceState: (_: unknown, __: string, url: string) => (address = url) },
    URLSearchParams,
  }
  runInNewContext(DEVICE_HEAD_SCRIPT, context)
  if (options.page) runInNewContext(String(pageDeviceHead({ frontmatter: { devices: options.page }, relativePath: 'x.md' } as never)[0]?.[2] ?? ''), context)
  return { device: dataset.device, showing: dataset.showing, stored: storage.get('vela-device'), address }
}

const MAC = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15'
const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1'
const WINDOWS = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0 Safari/537.36'
const GOOGLEBOT = 'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)'

test('the head script picks the visitor’s device', () => {
  assert.deepEqual(head({ ua: MAC }), { device: 'mac', showing: 'mac', stored: undefined, address: '/guide/x#top' })
  assert.equal(head({ ua: IPHONE }).device, 'iphone')
  assert.equal(head({ ua: MAC, touch: 5 }).device, 'ipad') // iPadOS says it's a Mac, with touch
  assert.equal(head({ ua: WINDOWS }).device, undefined)
  assert.equal(head({ ua: GOOGLEBOT }).device, undefined)
  assert.equal(head({ ua: MAC, stored: 'ipad' }).device, 'ipad')
  assert.equal(head({ ua: MAC, stored: 'nonsense' }).device, 'mac')
  assert.equal(head({ ua: MAC, blocked: true }).device, 'mac')
})

test('a link’s ?device= wins, is remembered and leaves the address', () => {
  assert.deepEqual(head({ ua: MAC, stored: 'mac', search: '?device=iphone' }), { device: 'iphone', showing: 'iphone', stored: 'iphone', address: '/guide/x#top' })
  assert.deepEqual(head({ ua: WINDOWS, search: '?a=1&device=ipad' }), { device: 'ipad', showing: 'ipad', stored: 'ipad', address: '/guide/x?a=1#top' })
  // Not a device: ignored, and still taken out.
  assert.deepEqual(head({ ua: MAC, search: '?device=pixel' }), { device: 'mac', showing: 'mac', stored: undefined, address: '/guide/x#top' })
  // Even from Googlebot: a link chose it.
  assert.equal(head({ ua: GOOGLEBOT, search: '?device=mac' }).device, 'mac')
})

test('the head script is safe to run again', () => {
  assert.deepEqual(head({ ua: MAC, set: { device: 'iphone', showing: 'mac' } }), { device: 'iphone', showing: 'mac', stored: undefined, address: '/guide/x#top' })
})

test('a page that doesn’t cover the visitor’s device shows its first', () => {
  assert.equal(head({ ua: IPHONE, page: ['mac'] }).showing, 'mac')
  assert.equal(head({ ua: MAC, page: ['iphone', 'ipad'] }).showing, 'iphone')
  assert.equal(head({ ua: IPHONE, page: ['iphone', 'ipad'] }).showing, 'iphone')
  assert.equal(head({ ua: WINDOWS, page: ['mac'] }).showing, undefined)
  assert.deepEqual(pageDeviceHead({ frontmatter: {}, relativePath: 'x.md' } as never), [])
})

// ─── Media files ─────────────────────────────────────────────────────────

/** An MP4 box: size, type, body. */
const box = (type: string, ...parts: Buffer[]) => {
  const body = Buffer.concat(parts)
  const head = Buffer.alloc(8)
  head.writeUInt32BE(body.length + 8)
  head.write(type, 4, 'latin1')
  return Buffer.concat([head, body])
}
function track(kind: string, codec: string, width: number, height: number) {
  const tkhd = Buffer.alloc(84) // version 0: 4 + 20 + 8 + 8 + 36, then width and height
  tkhd.writeUInt32BE(width << 16, 76)
  tkhd.writeUInt32BE(height << 16, 80)
  const hdlr = Buffer.alloc(24)
  hdlr.write(kind, 8, 'latin1')
  const entry = box(codec, Buffer.alloc(8))
  const stsd = Buffer.concat([Buffer.from([0, 0, 0, 0, 0, 0, 0, 1]), entry])
  return box('trak', box('tkhd', tkhd), box('mdia', box('hdlr', hdlr), box('minf', box('stbl', box('stsd', stsd)))))
}
const ftyp = box('ftyp', Buffer.from('isom\0\0\0\0isomavc1', 'latin1'))
const mdat = box('mdat', Buffer.alloc(16))

test('reads an MP4: size, codec, sound and where its index is', () => {
  const good = mp4Info(Buffer.concat([ftyp, box('moov', track('vide', 'avc1', 1170, 2532)), mdat]))
  assert.deepEqual({ ...good, tracks: undefined }, { tracks: undefined, width: 1170, height: 2532, codec: 'avc1', hasAudio: false, faststart: true })
  assert.deepEqual(clipProblems(good), [])

  const loud = mp4Info(Buffer.concat([ftyp, mdat, box('moov', track('vide', 'hvc1', 1920, 1080), track('soun', 'mp4a', 0, 0))]))
  assert.equal(loud?.hasAudio, true)
  assert.equal(loud?.faststart, false)
  assert.equal(clipProblems(loud).length, 3)
  assert.equal(mp4Info(Buffer.from('not a video at all')), undefined)
})

test('reads a WebP’s, an AVIF’s and a PNG’s size', () => {
  const png = Buffer.alloc(24)
  png.writeUInt32BE(0x89504e47, 0)
  png.writeUInt32BE(640, 16)
  png.writeUInt32BE(480, 20)
  assert.deepEqual(imageSize(png), { width: 640, height: 480 })
  const webp = Buffer.alloc(30)
  webp.write('RIFF', 0, 'ascii')
  webp.write('WEBPVP8X', 8, 'ascii')
  webp.writeUIntLE(1599, 24, 3)
  webp.writeUIntLE(1039, 27, 3)
  assert.deepEqual(imageSize(webp), { width: 1600, height: 1040 })
  // ftyp (brand avif), then a meta box holding ispe: version and flags, width, height.
  const avif = Buffer.alloc(64)
  avif.writeUInt32BE(24, 0)
  avif.write('ftypavif', 4, 'latin1')
  avif.write('ispe', 40, 'latin1')
  avif.writeUInt32BE(2560, 48)
  avif.writeUInt32BE(1664, 52)
  assert.deepEqual(imageSize(avif), { width: 2560, height: 1664 })
  const sizeless = Buffer.alloc(40)
  sizeless.write('ftypavif', 4, 'latin1')
  assert.equal(imageSize(sizeless), undefined)
})

// ─── docs:check ──────────────────────────────────────────────────────────

test('docs:check finds misspelled devices in a page’s source', () => {
  const source = [
    '---',
    'devices: [mac, iphnoe]',
    'alternatives:',
    '  ipda: { text: A, link: /a }',
    '  iphone:',
    '    text: B',
    '    link: /b',
    'deviceAlternative: { text: C, link: /c }',
    '---',
    '::: device mac tuoch',
    ':::',
    'Press <Device mac ipda>this</Device> or <Device touch>that</Device>.',
    '<Screenshot src="/screenshots/x.webp" devices="mac phone" alt="x" />',
    '<DeviceVideo name="tabs" devices="touch" alt="x" />',
  ].join('\n')
  const { problems, warnings } = lintDeviceSource(source, 'guide/x.md')
  assert.deepEqual(
    problems.map((p: string) => p.replace(/ isn't.*/, '')),
    ['guide/x.md:2: "iphnoe" in devices:', 'guide/x.md:3: "ipda" in alternatives:', 'guide/x.md:10: "tuoch" in ::: device', 'guide/x.md:12: "ipda" in <Device>', 'guide/x.md:13: "phone" in devices="…"'],
  )
  assert.equal(warnings.length, 1)
  assert.deepEqual(lintDeviceSource('---\nalternatives: { iphone: { text: A, link: /a }, ipadd: { text: B, link: /b } }\n---\n', 'y.md').problems.length, 1)
  assert.deepEqual(lintDeviceSource('---\ndevices:\n  - mac\n  - ipod\n---\n', 'z.md').problems.length, 1)
})

test('docs:check reads missing media and notes’ links from a built page', () => {
  const html = '<div class="vela-shots" data-missing-media="/screenshots/ios/iphone-x.webp /videos/ipad-tabs.mp4"></div><p class="device-note" data-for="ipad">This page is about the Mac. On iPad, see <a href="/guide/install#iphone-and-ipad">Install</a>. </p>'
  assert.deepEqual(missingMedia(html), ['/screenshots/ios/iphone-x.webp', '/videos/ipad-tabs.mp4'])
  assert.equal(describeMissing('/screenshots/ios/iphone-x.webp'), 'no iPhone screenshot /screenshots/ios/iphone-x.webp')
  assert.equal(describeMissing('/videos/ipad-tabs.mp4'), 'no iPad clip /videos/ipad-tabs.mp4')
  assert.equal(describeMissing('/videos/mac-tabs.webp'), 'no poster for the Mac clip, /videos/mac-tabs.webp')
  assert.deepEqual(noteLinks(html), ['/guide/install#iphone-and-ipad'])
  assert.match(brokenLink('/nonexistent-dist', '/guide/nope') ?? '', /isn't a page/)
})
