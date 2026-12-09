// Checks velairc.app's apple-app-site-association file: the one that lets
// channel links (https://velairc.app/join/?server=…&channel=…) open Vela.
// Apple's CDN fetches it from /.well-known/ and hands it to devices; Vela's
// entitlement (applinks:velairc.app) points there.
//
// It must name Vela (listed first, so it wins when both are installed) and
// Vela Dev, and claim /join/ and /join with a query and nothing else: every
// other page on the site has to keep opening in the browser.
//
// Used by scripts/check-site.mjs on the built site, and by the tests on
// public/.well-known/apple-app-site-association itself.

export const APP_IDS = ['FPFFBK7K5A.io.github.r3volution11.Vela', 'FPFFBK7K5A.io.github.r3volution11.Vela.dev']
export const JOIN_PATHS = ['/join/', '/join']

const COMPONENT_KEYS = new Set(['/', '?', '#', 'exclude', 'comment', 'caseSensitive', 'percentEncoded'])

/** Problems with the file's text; empty when it's right. */
export function checkAppSiteAssociation(text) {
  const problems = []
  let file
  try {
    file = JSON.parse(text)
  } catch (error) {
    return [`isn't valid JSON: ${error.message}`]
  }
  if (!file || typeof file !== 'object' || Array.isArray(file)) return ['must be a JSON object']

  const services = Object.keys(file)
  if (services.join() !== 'applinks') problems.push(`should hold only "applinks", not ${services.map((s) => `"${s}"`).join(', ')}`)
  const details = file.applinks?.details
  if (!Array.isArray(details) || details.length !== 1) return [...problems, 'applinks.details should be one entry, for Vela and Vela Dev']

  const [entry] = details
  if ('appID' in entry || 'paths' in entry) problems.push('uses the old appID/paths form; use appIDs and components')
  if (JSON.stringify(entry.appIDs) !== JSON.stringify(APP_IDS)) {
    problems.push(`appIDs should be exactly ${JSON.stringify(APP_IDS)} (Vela first), not ${JSON.stringify(entry.appIDs)}`)
  }

  const components = entry.components
  if (!Array.isArray(components) || !components.length) return [...problems, 'has no components']
  const claimed = new Set()
  for (const [index, component] of components.entries()) {
    const where = `component ${index + 1}`
    const unknown = Object.keys(component).filter((key) => !COMPONENT_KEYS.has(key))
    if (unknown.length) problems.push(`${where} has unknown keys: ${unknown.join(', ')}`)
    if (component.exclude === true) continue // Exclusions only narrow what's claimed.
    const path = component['/']
    if (!JOIN_PATHS.includes(path)) {
      problems.push(`${where} claims ${JSON.stringify(path ?? '*')}; only ${JOIN_PATHS.join(' and ')} may open Vela`)
      continue
    }
    // A bare /join/ explains channel links in the browser, so a query is required.
    const query = component['?']
    const needsQuery = query === '?*' || (query && typeof query === 'object' && Object.keys(query).length > 0)
    if (!needsQuery) problems.push(`${where} claims ${path} without requiring a query ("?": "?*")`)
    if (component.caseSensitive === false) problems.push(`${where} turns off case-sensitive matching`)
    claimed.add(path)
  }
  for (const path of JOIN_PATHS) if (!claimed.has(path)) problems.push(`doesn't claim ${path}`)
  return problems
}
