// Checks the website's analytics rules (who is asked, which links count).
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  APP_STORE_ID,
  PLACEMENTS,
  asksForConsent,
  cloudflareMayLoad,
  codeLanguage,
  decide,
  eventForLink,
  linkEventParams,
  pageLocation,
  searchTerm,
} from '../.vitepress/theme/analyticsRules.ts'
import { parseJoinLink, type KnownNetwork } from '../.vitepress/theme/joinLink.ts'
import { APP_STORE_URL, DOWNLOAD_URL } from '../.vitepress/theme/constants.ts'

const BASE = 'https://velairc.app/guide/install'

test('European time zones are asked first', () => {
  for (const zone of ['Europe/Berlin', 'Europe/London', 'Europe/Zurich', 'Europe/Dublin', 'Atlantic/Reykjavik', 'Atlantic/Canary', 'Atlantic/Azores', 'Africa/Ceuta', 'Arctic/Longyearbyen']) {
    assert.equal(asksForConsent(zone), true, zone)
  }
  for (const zone of ['America/Chicago', 'America/New_York', 'Asia/Tokyo', 'Australia/Sydney', 'Atlantic/Bermuda', 'Africa/Lagos', 'UTC', '']) {
    assert.equal(asksForConsent(zone), false, zone)
  }
})

test('a stored choice wins, then Global Privacy Control, then the time zone', () => {
  const us = 'America/Chicago'
  const eu = 'Europe/Paris'
  assert.deepEqual(decide({ choice: null, timeZone: us, globalPrivacyControl: false }), { load: true, ask: false })
  assert.deepEqual(decide({ choice: null, timeZone: eu, globalPrivacyControl: false }), { load: false, ask: true })
  assert.deepEqual(decide({ choice: 'granted', timeZone: eu, globalPrivacyControl: false }), { load: true, ask: false })
  assert.deepEqual(decide({ choice: 'denied', timeZone: us, globalPrivacyControl: false }), { load: false, ask: false })
  assert.deepEqual(decide({ choice: null, timeZone: us, globalPrivacyControl: true }), { load: false, ask: false })
  assert.deepEqual(decide({ choice: null, timeZone: eu, globalPrivacyControl: true }), { load: false, ask: false })
  // Choosing Allow on the Privacy page overrides Global Privacy Control.
  assert.deepEqual(decide({ choice: 'granted', timeZone: us, globalPrivacyControl: true }), { load: true, ask: false })
})

test('Vela.dmg links are downloads', () => {
  for (const href of [
    'https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg',
    'https://github.com/r3volution11/Vela-IRC/releases/download/v1.0.0/Vela.dmg',
  ]) {
    const event = eventForLink(href, BASE)
    assert.equal(event?.name, 'vela_download', href)
  }
  assert.deepEqual(eventForLink('https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg', BASE), {
    name: 'vela_download',
    params: { file_name: 'Vela.dmg', edition: 'direct' },
  })
  assert.deepEqual(eventForLink(DOWNLOAD_URL, BASE)?.params, { file_name: 'Vela.dmg', edition: 'direct' })
})

test('App Store links are downloads too, from the App Store', () => {
  // The site links the short form; the App Store's own links add a country,
  // Vela's name or a platform.
  assert.ok(APP_STORE_URL.endsWith(`/id${APP_STORE_ID}`), 'APP_STORE_ID matches constants.ts')
  for (const href of [
    APP_STORE_URL,
    'https://apps.apple.com/app/id6844703471',
    'https://apps.apple.com/us/app/vela-irc/id6844703471',
    'https://apps.apple.com/gb/app/vela-irc/id6844703471?platform=mac',
    'https://apps.apple.com/app/id6844703471/',
    'https://itunes.apple.com/app/id6844703471',
  ]) {
    assert.deepEqual(eventForLink(href, BASE), { name: 'vela_download', params: { edition: 'app_store' } }, href)
  }
  // Another app, or Apple's other pages, aren't Vela.
  for (const href of [
    'https://apps.apple.com/app/id68447034710',
    'https://apps.apple.com/app/id1234567890',
    'https://apps.apple.com/us/developer/someone/id6844703471x',
    'https://apps.apple.com/',
    'http://apps.apple.com/app/id6844703471',
    'https://example.com/app/id6844703471',
  ]) {
    assert.equal(eventForLink(href, BASE), null, href)
  }
})

test('a download says which edition it was, with where it was and the link', () => {
  const store = eventForLink(APP_STORE_URL, 'https://velairc.app/')!
  assert.deepEqual(linkEventParams(store, { url: APP_STORE_URL, text: 'Download on the App Store', placement: 'hero' }), {
    edition: 'app_store',
    link_url: APP_STORE_URL,
    link_text: 'Download on the App Store',
    placement: 'hero',
  })
  const dmg = eventForLink(DOWNLOAD_URL, 'https://velairc.app/')!
  assert.deepEqual(linkEventParams(dmg, { url: DOWNLOAD_URL, text: 'Download for Mac', placement: 'home_cta' }), {
    file_name: 'Vela.dmg',
    edition: 'direct',
    link_url: DOWNLOAD_URL,
    link_text: 'Download for Mac',
    placement: 'home_cta',
  })
})

test('the download components have their placements', () => {
  const index = (selector: string) => PLACEMENTS.findIndex(([selectors]) => selectors.split(',').map((s) => s.trim()).includes(selector))
  const placement = (selector: string) => PLACEMENTS[index(selector)]?.[1]
  assert.equal(placement('.nav-download'), 'nav_download')
  assert.equal(placement('.home-downloads'), 'home_downloads')
  assert.equal(placement('.download-card'), 'download_card')
  assert.equal(placement('.install-badge'), 'download_card')
  // The nav's button before the nav bar that holds it.
  assert.ok(index('.nav-download') < index('.VPNavBar'))
  // The home page's downloads keep the placements its buttons had, hero
  // and home_cta, so HomeDownloads' own comes after them. The hero is the
  // theme's own (HomeHero.vue), and its clicks stay `hero`.
  assert.equal(placement('.vela-hero'), 'hero')
  assert.ok(index('.vela-hero') < index('.home-downloads'))
  assert.ok(index('.VPHero') < index('.home-downloads'))
  assert.ok(index('.home-cta') < index('.home-downloads'))
  // All of them before the doc content's catch-all.
  for (const selector of ['.home-downloads', '.download-card', '.install-badge']) {
    assert.ok(index(selector) < index('.vp-doc'), selector)
  }
})

test('other repository links are typed', () => {
  const cases: [string, string][] = [
    ['https://github.com/r3volution11/Vela-IRC', 'repository'],
    ['https://github.com/r3volution11/Vela-IRC#building-from-source', 'repository'],
    ['https://github.com/r3volution11/Vela-IRC/issues/new/choose', 'issues'],
    ['https://github.com/r3volution11/Vela-IRC/discussions', 'discussions'],
    ['https://github.com/r3volution11/Vela-IRC/releases', 'releases'],
    ['https://github.com/r3volution11/Vela-IRC/pulls', 'pull_requests'],
    ['https://github.com/r3volution11/Vela-IRC/edit/main/website/guide/install.md', 'edit_page'],
    ['https://github.com/r3volution11/Vela-IRC/blob/main/ROADMAP.md', 'source'],
    ['https://github.com/r3volution11/Vela-IRC/tree/main/docs', 'source'],
    ['https://github.com/r3volution11/Vela-IRC.git', 'clone'],
  ]
  for (const [href, type] of cases) {
    assert.deepEqual(eventForLink(href, BASE), { name: 'github_repo_click', params: { link_type: type } }, href)
  }
})

test('links elsewhere are left to Google’s own outbound tracking', () => {
  for (const href of [
    '/guide/first-launch',
    '#uninstalling',
    'https://github.com/r3volution11',
    'https://github.com/r3volution11/Vela-IRC-other',
    'https://github.com/someone/Vela-IRC',
    'https://code.visualstudio.com',
    'mailto:someone@example.com',
    'http://[bad',
  ]) {
    assert.equal(eventForLink(href, BASE), null, href)
  }
})

test('code languages and search terms', () => {
  assert.equal(codeLanguage('language-jsonc vp-adaptive-theme active'), 'jsonc')
  assert.equal(codeLanguage('language-sh vp-adaptive-theme'), 'sh')
  assert.equal(codeLanguage('vp-adaptive-theme'), 'unknown')
  assert.equal(searchTerm('  tab   stacks '), 'tab stacks')
  assert.equal(searchTerm('a'), null)
  assert.equal(searchTerm('   '), null)
  assert.equal(searchTerm('x'.repeat(300))?.length, 100)
})

// ── Channel links (/join/) ───────────────────────────────────────────────
// A channel link's query names a server and a channel. None of it may reach
// analytics: not in page_location or page_referrer, and not in any event.

const SERVER = 'irc.probe-network.example'
const CHANNEL = '#secret-probe'
const JOIN_URL = `https://velairc.app/join/?server=${SERVER}:7000&channel=${encodeURIComponent(CHANNEL)}`
const LEAKS = [SERVER, 'probe-network', 'secret-probe', '7000', 'server=', 'channel=', '%23']

function assertNoLeak(value: unknown, what: string): void {
  const text = JSON.stringify(value)
  for (const leak of LEAKS) assert.ok(!text.includes(leak), `${what} carries ${leak}: ${text}`)
}

test('the join page is measured as its bare address', () => {
  const bare = 'https://velairc.app/join/'
  assert.equal(pageLocation(JOIN_URL), bare)
  // A raw # puts the channel in the hash: that goes too.
  assert.equal(pageLocation(`https://velairc.app/join/?server=${SERVER}&channel=#secret-probe`), bare)
  assert.equal(pageLocation(`https://velairc.app/join/#${CHANNEL}`), bare)
  assert.equal(pageLocation('https://velairc.app/join/'), bare)
  // Before GitHub Pages adds the slash, and the file it serves.
  assert.equal(pageLocation(`https://velairc.app/join?server=${SERVER}&channel=%23x`), 'https://velairc.app/join')
  assert.equal(pageLocation(`https://velairc.app/join/index.html?server=${SERVER}`), 'https://velairc.app/join/index.html')
  assert.equal(pageLocation(`https://velairc.app/join.html?server=${SERVER}`), 'https://velairc.app/join.html')
  assertNoLeak(pageLocation(JOIN_URL), 'page_location')
})

test('other pages keep their address as before', () => {
  for (const href of [
    'https://velairc.app/',
    'https://velairc.app/guide/install#uninstalling',
    'https://velairc.app/reference/settings?q=theme',
    'https://velairc.app/joined',
    'https://velairc.app/guide/joining-channels',
    'https://velairc.app/guide/join/?server=x',
  ]) {
    assert.equal(pageLocation(href), href)
  }
  assert.equal(pageLocation(''), '')
  assert.equal(pageLocation('not a url'), 'not a url')
})

test('a referrer that was a channel link loses its query too', () => {
  // page_referrer for the page after /join/ (a new tab, or the site's own page_view).
  assert.equal(pageLocation(JOIN_URL), 'https://velairc.app/join/')
  assert.equal(pageLocation('https://example.com/post?id=1'), 'https://example.com/post?id=1')
})

test('Open in Vela counts as a click, never where it goes', () => {
  const event = eventForLink(`vela://join?server=${SERVER}&channel=%23secret-probe`, JOIN_URL)
  assert.deepEqual(event, { name: 'open_in_vela', params: {} })
  const params = linkEventParams(event!, {
    url: `vela://join?server=${SERVER}&channel=%23secret-probe`,
    text: 'Open in Vela',
    placement: 'join_page',
  })
  assert.deepEqual(params, { placement: 'join_page' })
  assert.equal(eventForLink('vela://open?network=Libera.Chat&channel=%23vela', 'https://velairc.app/guide/automation')?.name, 'open_in_vela')
  // Downloads and GitHub links still send their (public) address.
  const download = eventForLink('https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg', JOIN_URL)!
  assert.deepEqual(linkEventParams(download, { url: 'https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg', text: 'Download Vela.dmg', placement: 'join_page' }), {
    file_name: 'Vela.dmg',
    edition: 'direct',
    link_url: 'https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg',
    link_text: 'Download Vela.dmg',
    placement: 'join_page',
  })
})

test("no link on the join page sends the server or channel", () => {
  const networks: KnownNetwork[] = [
    { name: 'Probe', host: SERVER, port: 6697, domain: 'probe-network.example', website: 'https://probe-network.example', selfSigned: false },
  ]
  const url = new URL(JOIN_URL)
  const result = parseJoinLink(url.search, url.hash, networks)
  assert.equal(result.kind, 'link')
  if (result.kind !== 'link') return
  const { link } = result
  assert.equal(link.network?.name, 'Probe')
  // Every link JoinChannel.vue shows, as the site's click tracking sees it.
  const links = [
    { href: link.velaURL, text: 'Open in Vela' },
    { href: link.ircURL, text: link.ircURL },
    { href: link.network!.website, text: `About ${link.network!.name}` },
    { href: '/guide/install', text: 'Get Vela' },
    { href: '/help/privacy#channel-links', text: 'Privacy' },
  ]
  for (const { href, text } of links) {
    const event = eventForLink(href, JOIN_URL)
    if (!event) continue // Not counted by the site. (Google's own outbound clicks are kept off these links: see JoinChannel.vue.)
    assertNoLeak({ name: event.name, ...linkEventParams(event, { url: href, text, placement: 'join_page' }) }, href)
  }
  // The page_view and the page after it.
  assertNoLeak({ page_location: pageLocation(JOIN_URL), page_referrer: pageLocation(JOIN_URL) }, 'page_view')
})

test('the join page has its own placement', () => {
  const index = PLACEMENTS.findIndex(([selector]) => selector === '.join-page')
  assert.ok(index >= 0)
  assert.equal(PLACEMENTS[index][1], 'join_page')
  // Before the doc content's catch-all, which would claim it first.
  assert.ok(index < PLACEMENTS.findIndex(([selector]) => selector === '.vp-doc'))
})

test('Cloudflare never sees a channel link', () => {
  const link = 'https://velairc.app/join/?server=irc.libera.chat&channel=%23vela'
  assert.equal(cloudflareMayLoad(BASE, ''), true)
  assert.equal(cloudflareMayLoad(BASE, 'https://mastodon.social/'), true)
  assert.equal(cloudflareMayLoad(link, ''), false)
  assert.equal(cloudflareMayLoad('https://velairc.app/join#x', ''), false)
  assert.equal(cloudflareMayLoad(BASE, link), false)
})
