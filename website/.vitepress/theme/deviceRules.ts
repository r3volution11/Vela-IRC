// The rules behind "Showing Steps For": which devices a page covers, which
// device's steps it shows a visitor, what it tells a visitor on a device it
// doesn't cover, and which pictures and clips stand for each device. Plain
// functions with no imports, shared by the build (devices.mts, config.mts),
// the theme's components and scripts/devices.test.ts.
//
// Two devices matter for every page view:
//
// - the visitor's device: their choice in Showing Steps For or a link's
//   `?device=`, remembered in this browser, else their browser's own
//   device. It's <html data-device>, and it dims sidebar pages that don't
//   cover it.
// - the device the page shows: the visitor's, when the page covers it,
//   otherwise the page's first device. It's <html data-showing>, and it
//   picks the device blocks, <Device> words, screenshots and clips.
//
// With no device known (search engines, no JavaScript, other computers and
// phones), neither is set, and every device's steps show, labeled.

export const DEVICES = ['mac', 'iphone', 'ipad'] as const
export type Device = (typeof DEVICES)[number]

export const isDevice = (value: unknown): value is Device => DEVICES.includes(value as Device)

/** The words a page can use for devices: `touch` is iPhone and iPad together. */
const WORDS: Record<string, readonly Device[]> = {
  mac: ['mac'],
  iphone: ['iphone'],
  ipad: ['ipad'],
  touch: ['iphone', 'ipad'],
}

/**
 * `mac`, `touch`, `iphone ipad`, `[mac, ipad]`… as devices, in the site's
 * order. Throws on a word that isn't a device, so a typo fails the build
 * instead of hiding steps.
 */
export function parseDevices(words: readonly unknown[] | string, where: string): Device[] {
  const list = typeof words === 'string' ? words.split(/[\s,]+/).filter(Boolean) : words
  if (list.length === 0) throw new Error(`${where}: no devices given; use mac, iphone, ipad or touch`)
  const chosen = new Set<Device>()
  for (const word of list) {
    const devices = typeof word === 'string' ? WORDS[word.trim()] : undefined
    if (!devices) throw new Error(`${where}: "${String(word)}" isn't a device; use mac, iphone, ipad or touch`)
    devices.forEach((device) => chosen.add(device))
  }
  return DEVICES.filter((device) => chosen.has(device))
}

/** "Mac", "iPhone", "iPad": the switch's buttons and the sidebar's tags. */
export const deviceName = (device: Device): string => ({ mac: 'Mac', iphone: 'iPhone', ipad: 'iPad' })[device]

const join = (names: string[], and = 'and') =>
  names.length > 1 ? `${names.slice(0, -1).join(', ')} ${and} ${names.at(-1)}` : (names[0] ?? '')

/** "the Mac", "iPhone", "iPhone and iPad", "the Mac and iPad": in a sentence. */
export function devicePhrase(devices: readonly Device[]): string {
  return join(devices.map((device) => (device === 'mac' ? 'the Mac' : deviceName(device))))
}

/** The tag for a page about some devices: "Mac", "iPhone & iPad". */
export function deviceBadge(devices: readonly Device[]): string {
  return devices.map(deviceName).join(' & ')
}

/** "On the Mac", "On iPhone", "On iPhone and iPad": a label over steps or a picture. */
export const deviceLabel = (devices: readonly Device[]): string => `On ${devicePhrase(devices)}`

// ─── Pages ───────────────────────────────────────────────────────────────

export type Alternative = { text: string; link: string }

export type Coverage = {
  /** The devices the page has instructions for, in the site's order. */
  devices: Device[]
  /** The devices it doesn't cover. */
  missing: Device[]
  /** Where to go instead, for each missing device that has somewhere. */
  alternatives: Partial<Record<Device, Alternative>>
}

function alternativeFrom(value: unknown, where: string): Alternative {
  const alt = value as Partial<Alternative> | null
  if (!alt || typeof alt !== 'object' || typeof alt.text !== 'string' || !alt.text.trim() || typeof alt.link !== 'string' || !alt.link.trim()) {
    throw new Error(`${where}: an alternative needs { text: …, link: … }`)
  }
  if (!/^(\/|https?:\/\/)/.test(alt.link)) throw new Error(`${where}: an alternative's link starts with / (a page on this site), like /guide/siri-shortcuts`)
  return { text: alt.text.trim(), link: alt.link.trim() }
}

/**
 * A page's frontmatter as coverage:
 *
 *   devices: [mac]                       # omitted: all three
 *   alternatives:                        # per missing device (touch: both)
 *     iphone: { text: Siri & Shortcuts, link: /guide/siri-shortcuts }
 *   alternative: { text: …, link: … }    # or one for every missing device
 *
 * `deviceAlternative` is the old name of `alternative`. Throws on unknown
 * devices, an alternative for a device the page covers, or one without its
 * text or link.
 */
export function pageCoverage(frontmatter: Record<string, unknown> | undefined, where = 'a page'): Coverage {
  const fm = frontmatter ?? {}
  const devices = fm.devices === undefined || fm.devices === null ? [...DEVICES] : parseDevices(fm.devices as string | unknown[], `${where} (devices)`)
  const missing = DEVICES.filter((device) => !devices.includes(device))
  const alternatives: Partial<Record<Device, Alternative>> = {}

  const shared = fm.alternative ?? fm.deviceAlternative
  if (shared !== undefined && shared !== null) {
    const alt = alternativeFrom(shared, `${where} (alternative)`)
    missing.forEach((device) => (alternatives[device] = alt))
  }
  const each = fm.alternatives
  if (each !== undefined && each !== null) {
    if (typeof each !== 'object' || Array.isArray(each)) throw new Error(`${where}: alternatives is a map of devices, like iphone: { text: …, link: … }`)
    for (const [key, value] of Object.entries(each as Record<string, unknown>)) {
      const alt = alternativeFrom(value, `${where} (alternatives.${key})`)
      for (const device of parseDevices([key], `${where} (alternatives)`)) {
        if (devices.includes(device)) throw new Error(`${where}: alternatives.${key} is for ${deviceName(device)}, which the page covers; list only devices missing from devices:`)
        alternatives[device] = alt
      }
    }
  }
  return { devices, missing, alternatives }
}

/** The device a page shows: the visitor's when it covers it, else its first. None when the visitor's device isn't known. */
export function shownDevice(visitor: Device | null | undefined, covered: readonly Device[]): Device | null {
  if (!visitor) return null
  return covered.includes(visitor) ? visitor : (covered[0] ?? visitor)
}

/** A link's `?device=`: the device, null when it names none, undefined when the link has no `device`. */
export function deviceFromSearch(search: string): Device | null | undefined {
  const value = new URLSearchParams(search).get('device')
  if (value === null) return undefined
  const device = value.trim().toLowerCase()
  return isDevice(device) ? device : null
}

/** The address without its `device` parameter, keeping the rest and the hash. */
export function withoutDeviceParam(pathname: string, search: string, hash: string): string {
  const params = new URLSearchParams(search)
  params.delete('device')
  const rest = params.toString()
  return `${pathname}${rest ? `?${rest}` : ''}${hash}`
}

export type Note = {
  /** Who sees it: the missing devices it's for, or `none` (no device known: every missing device at once). */
  for: string
  /** "This page is about the Mac." */
  about: string
  /** "On iPhone and iPad, see", then the link; none without an alternative. */
  links: { lead: string; alternative: Alternative }[]
}

/**
 * The notes at the top of a page for visitors on devices it doesn't cover:
 * "This page is about the Mac. On iPhone, see Siri & Shortcuts." One per
 * missing device (devices that share an alternative share a note), and one
 * with all of them for visitors whose device isn't known.
 */
export function pageNotes(coverage: Coverage): Note[] {
  if (coverage.missing.length === 0) return []
  const about = `This page is about ${devicePhrase(coverage.devices)}.`
  const groups: { devices: Device[]; alternative?: Alternative }[] = []
  for (const device of coverage.missing) {
    const alternative = coverage.alternatives[device]
    const group = groups.find((g) => g.alternative?.link === alternative?.link && g.alternative?.text === alternative?.text)
    if (group) group.devices.push(device)
    else groups.push({ devices: [device], alternative })
  }
  const links = (group: (typeof groups)[number]) =>
    group.alternative ? [{ lead: `On ${devicePhrase(group.devices)}, see`, alternative: group.alternative }] : []
  const notes: Note[] = groups.map((group) => ({ for: group.devices.join(' '), about, links: links(group) }))
  notes.push({ for: 'none', about, links: groups.flatMap(links) })
  return notes
}

/**
 * Why a device's button in Showing Steps For is off, for its popover:
 * "Alfred & Raycast has no iPhone instructions: it's about the Mac. On
 * iPhone, see Siri & Shortcuts."
 */
export function missingReason(title: string, device: Device, coverage: Coverage): { text: string; lead?: string; alternative?: Alternative } {
  const name = title.trim() || 'This page'
  const text = `${name} has no ${deviceName(device)} instructions: it's about ${devicePhrase(coverage.devices)}.`
  const alternative = coverage.alternatives[device]
  return alternative ? { text, lead: `On ${devicePhrase([device])}, see`, alternative } : { text }
}

// ─── Screenshots ─────────────────────────────────────────────────────────

/**
 * A Mac screenshot's iPhone or iPad version, by name:
 * `/screenshots/settings-dock.webp` → `/screenshots/ios/iphone-settings-dock.webp`,
 * and `/screenshots/app-icons-light.webp` → `/screenshots/ios/ipad-app-icons-light.webp`.
 * A folder becomes part of the name (`a/b.webp` → `ios/iphone-a-b.webp`).
 */
export function touchShot(path: string, device: 'iphone' | 'ipad'): string {
  const match = path.match(/^\/?screenshots\/(.+)$/)
  if (!match) return path
  return `/screenshots/ios/${device}-${match[1].replace(/\//g, '-')}`
}

/** An image already made for iPhone or iPad (`/screenshots/ios/…`), shown as it is. */
export const isTouchShot = (path: string): boolean => /^\/?screenshots\/ios\//.test(path)

export type ShotVariant = {
  /** Whose picture it is. */
  device: Device
  src: string
  light?: string
  /** The devices it shows for: its own, and any whose own picture is missing. */
  devices: Device[]
  /** Devices it stands in for, labeled "On the Mac" there. */
  fallbackFor: Device[]
}

/**
 * The pictures a <Screenshot> shows, one per device that has its own:
 * the devices the page covers and the screen exists on (`only`; the Mac
 * shot's name finds the others). A device whose picture is missing gets
 * the Mac's, and its path goes in `missing` for docs:check.
 */
export function screenshotVariants(options: {
  src: string
  light?: string
  covered: readonly Device[]
  only?: readonly Device[]
  has: (path: string) => boolean
}): { variants: ShotVariant[]; missing: string[] } {
  const { src, light, covered, has } = options
  const only = options.only ?? DEVICES
  let wanted = DEVICES.filter((device) => covered.includes(device) && only.includes(device))
  if (wanted.length === 0) wanted = DEVICES.filter((device) => only.includes(device))

  const missing: string[] = []
  const variants: ShotVariant[] = []
  const fallbacks: Device[] = []
  for (const device of wanted) {
    if (device === 'mac') {
      variants.push({ device, src, light, devices: ['mac'], fallbackFor: [] })
      continue
    }
    const own = touchShot(src, device)
    if (!has(own)) {
      missing.push(own)
      fallbacks.push(device)
      continue
    }
    let ownLight: string | undefined
    if (light) {
      ownLight = touchShot(light, device)
      if (!has(ownLight)) {
        missing.push(ownLight)
        ownLight = undefined
      }
    }
    variants.push({ device, src: own, light: ownLight, devices: [device], fallbackFor: [] })
  }
  if (fallbacks.length) {
    let mac = variants.find((variant) => variant.device === 'mac')
    if (!mac) {
      mac = { device: 'mac', src, light, devices: [], fallbackFor: [] }
      variants.unshift(mac)
    }
    const own = mac.devices
    mac.devices = DEVICES.filter((device) => own.includes(device) || fallbacks.includes(device))
    mac.fallbackFor = fallbacks
  }
  variants.sort((a, b) => DEVICES.indexOf(a.device) - DEVICES.indexOf(b.device))
  return { variants, missing }
}

// ─── Clips ───────────────────────────────────────────────────────────────

/** A clip's file and its poster: `/videos/iphone-quick-connect.mp4` and `.webp`. */
export function clipFiles(name: string, device: Device): { src: string; poster: string } {
  return { src: `/videos/${device}-${name}.mp4`, poster: `/videos/${device}-${name}.webp` }
}

/** "quick-connect" → "Quick Connect": the clip's name on its Play and Pause button. */
export function clipName(name: string): string {
  return name
    .split(/[-_\s]+/)
    .filter(Boolean)
    .map((word) => word[0].toUpperCase() + word.slice(1))
    .join(' ')
}

/**
 * The clips a <DeviceVideo> shows: one per device the page covers (and the
 * clip is for) that has its file. A missing clip is left out, and its path
 * goes in `missing`, as does a missing poster.
 */
export function videoVariants(options: {
  name: string
  covered: readonly Device[]
  only?: readonly Device[]
  has: (path: string) => boolean
}): { variants: { device: Device; src: string; poster?: string }[]; missing: string[] } {
  const only = options.only ?? DEVICES
  let wanted = DEVICES.filter((device) => options.covered.includes(device) && only.includes(device))
  if (wanted.length === 0) wanted = DEVICES.filter((device) => only.includes(device))
  const missing: string[] = []
  const variants: { device: Device; src: string; poster?: string }[] = []
  for (const device of wanted) {
    const { src, poster } = clipFiles(options.name, device)
    if (!options.has(src)) {
      missing.push(src)
      continue
    }
    if (!options.has(poster)) missing.push(poster)
    variants.push({ device, src, poster: options.has(poster) ? poster : undefined })
  }
  return { variants, missing }
}
