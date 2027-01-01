// The decisions behind the site's analytics, kept free of the DOM and of
// VitePress so scripts/analytics.test.ts can check them with plain Node.
// analytics.ts does the wiring.

/** A visitor's stored choice, or none yet. */
export type Choice = 'granted' | 'denied' | null

/**
 * Countries where analytics waits for consent: the EU, the rest of the EEA,
 * the UK and Switzerland. Google's tag uses this list for its own consent
 * default, by the visitor's IP address.
 */
export const CONSENT_REGIONS = [
  'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU', 'IE',
  'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK', 'SI', 'ES', 'SE',
  'IS', 'LI', 'NO',
  'GB', 'CH',
]

/**
 * Whether to ask before measuring, judged from the browser's time zone (a
 * static site can't see the visitor's country). Every Europe/ zone counts,
 * plus the Atlantic and Arctic zones of EEA countries and Spain's Ceuta.
 * Asking someone in Istanbul or Kyiv as well does no harm.
 */
export function asksForConsent(timeZone: string): boolean {
  return /^(Europe\/|Atlantic\/(Reykjavik|Canary|Madeira|Azores|Faroe)$|Africa\/Ceuta$|Arctic\/Longyearbyen$)/.test(timeZone)
}

/** Whether the analytics tag may load, and whether the banner should ask. */
export function decide(input: {
  choice: Choice
  timeZone: string
  globalPrivacyControl: boolean
}): { load: boolean; ask: boolean } {
  if (input.choice === 'granted') return { load: true, ask: false }
  if (input.choice === 'denied') return { load: false, ask: false }
  // Global Privacy Control is a standing "no": don't load, don't nag.
  if (input.globalPrivacyControl) return { load: false, ask: false }
  if (asksForConsent(input.timeZone)) return { load: false, ask: true }
  return { load: true, ask: false }
}

/**
 * Pages whose address says something about the visitor: /join/'s query and
 * hash name a server and a channel (a channel link). Analytics only ever
 * gets these pages' bare address.
 */
const PRIVATE_PATHS = /^\/join(\/|\/index\.html|\.html)?$/

/**
 * The address analytics may see for a page: as it is, except on a private
 * page, where it loses its query and hash (`https://velairc.app/join/`).
 * Used for page_location, and for page_referrer, which can be one of them.
 */
export function pageLocation(href: string): string {
  let url: URL
  try {
    url = new URL(href)
  } catch {
    return href
  }
  if (!PRIVATE_PATHS.test(url.pathname)) return href
  return url.origin + url.pathname
}

/**
 * Whether Cloudflare's counter may load here. It reads the page's address and
 * referrer by itself, so unlike Google's tag it can't be given a bare one: it
 * stays away when either is a private page's.
 */
export function cloudflareMayLoad(href: string, referrer: string): boolean {
  return [href, referrer].every((address) => {
    try {
      return !PRIVATE_PATHS.test(new URL(address).pathname)
    } catch {
      return true
    }
  })
}

/**
 * Where on the page a link sits, from the classes of its ancestors; the
 * first match wins. The home page's downloads (HomeDownloads.vue) keep the
 * placements its buttons had before, `hero` and `home_cta`, so they compare
 * across releases; `home_downloads` is for that component anywhere else.
 */
export const PLACEMENTS: [selector: string, placement: string][] = [
  ['.nav-download', 'nav_download'],
  ['.VPNavScreen', 'mobile_menu'],
  ['.VPSocialLinks', 'social_links'],
  ['.VPNavBar', 'nav'],
  ['.vela-hero, .VPHero, .VPHomeHero', 'hero'],
  ['.home-cta', 'home_cta'],
  ['.home-downloads', 'home_downloads'],
  ['.download-card, .install-badge', 'download_card'],
  ['.edit-link, .VPDocFooter', 'doc_footer'],
  ['.join-page', 'join_page'],
  ['.VPFooter', 'footer'],
  ['.VPSidebar', 'sidebar'],
  ['.vp-doc', 'content'],
]

const REPO_PATH = '/r3volution11/vela-irc'
/**
 * Vela's App Store ID (theme/constants.ts's APP_STORE_URL): one page for
 * iPhone, iPad and the Mac App Store edition.
 */
export const APP_STORE_ID = '6844703471'

/**
 * A download's `edition`: `direct` for Vela.dmg (with its `file_name`), or
 * `app_store` for Vela's App Store page.
 */
export type DownloadParams = { file_name: string; edition: 'direct' } | { edition: 'app_store' }

export type LinkEvent =
  | { name: 'vela_download'; params: DownloadParams }
  | { name: 'github_repo_click'; params: { link_type: string } }
  | { name: 'open_in_vela'; params: Record<string, never> }

/**
 * The event for a click on this link, if it's one we count: a Vela download
 * (Vela.dmg, or Vela's page on the App Store, told apart by `edition`), any
 * other link into Vela's GitHub repository, or a vela:// link (that one was
 * clicked, never where it goes). Other outbound links are left to Google's
 * own outbound-click measurement.
 */
export function eventForLink(href: string, base: string): LinkEvent | null {
  let url: URL
  try {
    url = new URL(href, base)
  } catch {
    return null
  }
  if (url.protocol === 'vela:') return { name: 'open_in_vela', params: {} }
  if (url.protocol === 'https:' && (url.hostname === 'apps.apple.com' || url.hostname === 'itunes.apple.com')) {
    // https://apps.apple.com/app/id6844703471, or with a country and name
    // (/us/app/vela-irc/id6844703471), and any query (?platform=mac).
    return new RegExp(`/id${APP_STORE_ID}/?$`).test(url.pathname) ? { name: 'vela_download', params: { edition: 'app_store' } } : null
  }
  if (url.hostname !== 'github.com') return null
  const path = url.pathname.toLowerCase()
  if (path !== REPO_PATH && !path.startsWith(`${REPO_PATH}/`) && path !== `${REPO_PATH}.git`) return null

  const rest = path.slice(REPO_PATH.length)
  if (/^\/releases\/(latest\/)?download\/.+\.dmg$/.test(rest)) {
    return { name: 'vela_download', params: { file_name: url.pathname.split('/').pop() ?? '', edition: 'direct' } }
  }

  const type =
    rest === '.git' ? 'clone'
    : rest.startsWith('/issues') ? 'issues'
    : rest.startsWith('/discussions') ? 'discussions'
    : rest.startsWith('/releases') ? 'releases'
    : rest.startsWith('/pull') ? 'pull_requests'
    : rest.startsWith('/edit/') ? 'edit_page'
    : rest.startsWith('/blob/') || rest.startsWith('/tree/') ? 'source'
    : 'repository'
  return { name: 'github_repo_click', params: { link_type: type } }
}

/**
 * Everything a link click sends: the event's own parameters, where the link
 * sits, and for links to GitHub, the link itself. A vela:// link's address
 * and text stay out: on /join/ they name the server and channel.
 */
export function linkEventParams(
  event: LinkEvent,
  link: { url: string; text: string; placement: string },
): Record<string, string> {
  if (event.name === 'open_in_vela') return { placement: link.placement }
  return { ...event.params, link_url: link.url, link_text: link.text, placement: link.placement }
}

/** The language of a code block, from its `language-xxx` class. */
export function codeLanguage(className: string): string {
  return /(?:^|\s)language-([\w+#-]+)/.exec(className)?.[1] ?? 'unknown'
}

/** A search term worth counting: trimmed, at least two characters, capped. */
export function searchTerm(raw: string): string | null {
  const term = raw.trim().replace(/\s+/g, ' ')
  return term.length >= 2 ? term.slice(0, 100) : null
}
