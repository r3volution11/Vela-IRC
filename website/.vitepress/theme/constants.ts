// Shared with the browser bundle (seo.mts holds the same values for the
// build, where it also reads files).
export const REPO_URL = 'https://github.com/r3volution11/Vela-IRC'
/** The release workflow publishes a stable asset with exactly this name. */
export const DOWNLOAD_URL = `${REPO_URL}/releases/latest/download/Vela.dmg`
export const RELEASES_URL = `${REPO_URL}/releases`
/**
 * Vela IRC on the App Store: one product page for iPhone, iPad and the Mac
 * App Store edition (universal purchase), which opens in the store app that
 * fits the device. Its App Store Connect Apple ID.
 */
export const APP_STORE_URL = 'https://apps.apple.com/app/id6844703471'

/**
 * Whether the Mac App Store edition is out. While it's false (2.0 went out
 * on iPhone and iPad first, with the Mac version still in App Review), the
 * pages that send Macs to the Mac App Store say it's coming soon instead:
 * the product page shows only the iPhone and iPad app until then. Set it to
 * true once Apple releases the Mac version.
 */
export const MAC_APP_STORE_READY = true

// velairc.app's Google tag and the Google Analytics property it sends to.
// Only the website uses them: the Vela app has no analytics at all.
export const GOOGLE_TAG_ID = 'GTM-NW39HSC7'
export const GA_MEASUREMENT_ID = 'G-5N9PPPQBPR'
/**
 * velairc.app's token for Cloudflare Web Analytics, from its snippet in the
 * Cloudflare dashboard (it isn't a secret). While it's empty, nothing of
 * Cloudflare's loads.
 */
export const CLOUDFLARE_BEACON_TOKEN = 'cf78cf38b3234955a95a478fb3976c1d'
/** The only hosts that load analytics; local previews and forks never do. */
export const ANALYTICS_HOSTS = ['velairc.app', 'www.velairc.app']
