// Checks the built site (.vitepress/dist) before it's deployed: every page
// has its own canonical URL, social tags and valid schema.org data, and
// every screenshot it shows; the home page and the Install page offer the
// download and the App Store, and every App Store badge has its words for
// screen readers; no page loads Google's tag before its consent check runs;
// the sitemap lists every page; the files GitHub Pages needs are present;
// the app's update feed (appcast.xml) is valid; channel links have their
// page (/join/) and the association file that opens them in Vela; and the
// guide's devices (device-checks.mjs): device names are real, notes for
// other devices point to real pages, and every device a page covers has its
// own screenshots and clips.
//
//   npm run docs:build && npm run docs:check
//   npm run docs:check -- --strict-media
//
// A missing iPhone or iPad screenshot or clip is a warning, as they're made
// separately from the pages; --strict-media makes it an error, as are clips
// that aren't silent H.264 MP4s that can start playing straight away.

import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { dirname, join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'
import { checkAppcast } from './appcast.mjs'
import { checkAppSiteAssociation } from './app-site-association.mjs'
import { brokenLink, describeMissing, lintDeviceSource, missingMedia, noteLinks } from './device-checks.mjs'
import { clipProblems, mp4Info } from './media.mjs'

const SITE = 'https://velairc.app'
const DOWNLOAD_URL = 'https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg'
/** Vela on the App Store: iPhone, iPad and the Mac App Store edition (theme/constants.ts). */
const APP_STORE_URL = 'https://apps.apple.com/app/id6844703471'
const website = join(dirname(fileURLToPath(import.meta.url)), '..')
const dist = join(website, '.vitepress', 'dist')
const strictMedia = process.argv.includes('--strict-media')

const problems = []
const problem = (page, message) => problems.push(`${page}: ${message}`)
const warnings = []
/** Missing or unfit media: a warning, or with --strict-media a problem. */
const mediaProblem = (where, message) => (strictMedia ? problems : warnings).push(`${where}: ${message}`)

if (!existsSync(dist)) {
  console.error('check-site: no build found; run `npm run docs:build` first')
  process.exit(1)
}

function htmlFiles(dir) {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name)
    if (statSync(path).isDirectory()) return name === 'assets' ? [] : htmlFiles(path)
    return name.endsWith('.html') && name !== '404.html' ? [path] : []
  })
}

const pages = htmlFiles(dist)
const decode = (text) => text.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;/g, "'")
const attr = (html, selector) => {
  const match = html.match(selector)
  return match ? decode(match[1]) : undefined
}

for (const file of pages) {
  const page = relative(dist, file)
  const html = readFileSync(file, 'utf8')
  const head = html.slice(0, html.indexOf('</head>'))
  const url = `${SITE}/${page.replace(/(^|\/)index\.html$/, '$1').replace(/\.html$/, '')}`

  const canonicals = [...head.matchAll(/<link rel="canonical" href="([^"]+)"/g)].map((m) => m[1])
  if (canonicals.length !== 1) problem(page, `expected 1 canonical link, found ${canonicals.length}`)
  else if (canonicals[0] !== url) problem(page, `canonical is ${canonicals[0]}, expected ${url}`)

  if (attr(head, /property="og:url" content="([^"]+)"/) !== url) problem(page, 'og:url is missing or wrong')
  for (const tag of ['og:title', 'og:description', 'og:image', 'og:type']) {
    if (!attr(head, new RegExp(`property="${tag}" content="([^"]+)"`))) problem(page, `missing ${tag}`)
  }
  for (const tag of ['twitter:card', 'twitter:title', 'twitter:description', 'twitter:image']) {
    if (!attr(head, new RegExp(`name="${tag}" content="([^"]+)"`))) problem(page, `missing ${tag}`)
  }
  const description = attr(head, /<meta name="description" content="([^"]+)"/)
  if (!description) problem(page, 'missing meta description')
  else if (description.length > 200) problem(page, `meta description is ${description.length} characters; keep it under 200`)

  const title = attr(head, /<title>([^<]+)<\/title>/)
  if (!title) problem(page, 'missing <title>')
  else if ((title.match(/Vela/g) || []).length > 1) problem(page, `title repeats the name: "${title}"`)

  const ld = head.match(/<script type="application\/ld\+json">(.*?)<\/script>/s)
  if (!ld) {
    problem(page, 'missing JSON-LD')
  } else {
    try {
      const graph = JSON.parse(ld[1])['@graph']
      const types = graph.map((node) => node['@type']).flat()
      for (const type of ['WebSite', 'SoftwareApplication', 'BreadcrumbList']) {
        if (!types.includes(type)) problem(page, `JSON-LD has no ${type}`)
      }
      const app = graph.find((node) => node['@type'] === 'SoftwareApplication')
      if (app && (app.downloadUrl !== DOWNLOAD_URL || app.offers?.price !== '0' || !app.operatingSystem)) {
        problem(page, 'SoftwareApplication needs downloadUrl, operatingSystem and a free offer')
      }
    } catch (error) {
      problem(page, `JSON-LD doesn't parse: ${error.message}`)
    }
  }

  if (page === 'index.html' && !html.includes(`href="${DOWNLOAD_URL}"`)) problem(page, 'no download link')
  if ((page === 'index.html' || page === 'guide/install.html') && !html.includes(`href="${APP_STORE_URL}"`)) problem(page, 'no App Store link')
  if (page === 'guide/install.html' && !html.includes(`href="${DOWNLOAD_URL}"`)) problem(page, 'no download link')

  // Apple's App Store badges (public/badges) are pictures of words: each
  // needs them as its alt text ("Download on the App Store").
  for (const [img, src] of html.matchAll(/<img\b[^>]*\ssrc="([^"]*\/badges\/[^"]*)"[^>]*>/g)) {
    if (!/\salt="[^"]+"/.test(img)) problem(page, `an App Store badge has no alt text: ${img.slice(0, 120)}`)
    if (src.startsWith('/') && !existsSync(join(dist, decodeURIComponent(src)))) problem(page, `shows ${src}, which isn't in public/`)
  }

  // Every screenshot and clip poster a page shows is in the build (a
  // missing one would otherwise show as a broken image).
  for (const [, src] of html.matchAll(/\ssrc="(\/(?:screenshots|videos)\/[^"?#]+)"/g)) {
    if (!existsSync(join(dist, decodeURIComponent(src)))) problem(page, `shows ${src}, which isn't in public/`)
  }

  // Each device a page covers has its own screenshots and clips
  // (<Screenshot> and <DeviceVideo> list what they're missing).
  for (const path of new Set(missingMedia(html))) mediaProblem(page, describeMissing(path))

  // "On iPhone, see …" leads to a real page (a page's `alternatives`).
  for (const href of noteLinks(html)) {
    const broken = brokenLink(dist, href)
    if (broken) problem(page, `its note for other devices links to ${broken}; fix alternatives: in its frontmatter`)
  }

  // Google's tag is loaded by theme/analytics.ts once a visitor may be
  // measured. A tag written into the page itself would load for everyone,
  // EU visitors who haven't answered included.
  if (/googletagmanager\.com|google-analytics\.com|cloudflareinsights\.com/.test(html)) problem(page, "loads analytics directly; analytics.ts must load them after the consent check")
}

const sitemap = existsSync(join(dist, 'sitemap.xml')) ? readFileSync(join(dist, 'sitemap.xml'), 'utf8') : ''
if (!sitemap) problems.push('sitemap.xml is missing')
for (const file of pages) {
  const url = `${SITE}/${relative(dist, file).replace(/(^|\/)index\.html$/, '$1').replace(/\.html$/, '')}`
  if (sitemap && !sitemap.includes(`<loc>${url}</loc>`)) problems.push(`sitemap.xml doesn't list ${url}`)
}

if (readFileSync(join(dist, 'CNAME'), 'utf8').trim() !== 'velairc.app') problems.push('CNAME must contain velairc.app')
if (!readFileSync(join(dist, 'robots.txt'), 'utf8').includes(`Sitemap: ${SITE}/sitemap.xml`)) problems.push('robots.txt must point at the sitemap')
for (const asset of ['og-image.jpg', 'favicon.ico', 'apple-touch-icon.png', 'logo.png']) {
  if (!existsSync(join(dist, asset))) problems.push(`${asset} is missing`)
}

// The update feed Vela's updater reads at https://velairc.app/appcast.xml.
const appcast = join(dist, 'appcast.xml')
if (!existsSync(appcast)) problems.push("appcast.xml (the app's update feed) is missing")
else for (const problem of checkAppcast(readFileSync(appcast, 'utf8'))) problems.push(`appcast.xml: ${problem}`)

// Channel links: https://velairc.app/join/?server=…&channel=… opens Vela
// where it's installed (the association file, which Apple's CDN fetches from
// /.well-known/; it has no extension), and /join/ everywhere else.
const association = join(dist, '.well-known', 'apple-app-site-association')
if (!existsSync(association)) problems.push('.well-known/apple-app-site-association (channel links open Vela with it) is missing')
else for (const problem of checkAppSiteAssociation(readFileSync(association, 'utf8'))) problems.push(`.well-known/apple-app-site-association: ${problem}`)
if (!existsSync(join(dist, 'join', 'index.html'))) problems.push('join/index.html, where channel links land without Vela, is missing')

// Device names in the pages' sources, misspellings the build can't see
// included (<Device mac iphnoe>). README.md and AGENTS.md are notes about
// the site, not pages (srcExclude in config.mts).
function markdownFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    if (entry.name.startsWith('.') || ['node_modules', '_generated', 'public', 'scripts', 'README.md', 'AGENTS.md'].includes(entry.name)) return []
    const path = join(dir, entry.name)
    return entry.isDirectory() ? markdownFiles(path) : entry.name.endsWith('.md') ? [path] : []
  })
}
for (const file of markdownFiles(website)) {
  const lint = lintDeviceSource(readFileSync(file, 'utf8'), relative(website, file))
  problems.push(...lint.problems)
  warnings.push(...lint.warnings)
}

// Clips are silent H.264 MP4s that can start playing before they've all
// downloaded (CONTRIBUTING.md, Writing for Mac, iPhone and iPad).
const videos = join(dist, 'videos')
if (existsSync(videos)) {
  for (const name of readdirSync(videos).filter((name) => name.endsWith('.mp4')).sort()) {
    for (const message of clipProblems(mp4Info(readFileSync(join(videos, name))))) mediaProblem(`videos/${name}`, message)
  }
}

if (warnings.length) {
  console.warn(`check-site: ${warnings.length} warning(s)${strictMedia ? '' : ' (missing media fails with --strict-media)'}\n  ${warnings.join('\n  ')}`)
}
if (problems.length) {
  console.error(`check-site: ${problems.length} problem(s)\n  ${problems.join('\n  ')}`)
  process.exit(1)
}
console.log(`check-site: ${pages.length} pages OK${warnings.length ? `, ${warnings.length} warning(s)` : ''}`)
