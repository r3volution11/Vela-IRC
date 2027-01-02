// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// The decisions behind the short links, free of Cloudflare's APIs so the
// tests can check them with plain Node.

export const HOME = 'https://velairc.app/'

/** The places a link is posted: the utm_source, and the ending of its name. */
export const NETWORKS = [
  { source: 'x', label: 'X', ending: 'x' },
  { source: 'mastodon', label: 'Mastodon', ending: 'm' },
] as const

/** What kind of place it is: the utm_medium Google Analytics sorts visits by. */
export const MEDIUMS = [
  { value: 'social', label: 'Social post' },
  { value: 'email', label: 'Email' },
  { value: 'referral', label: 'Website, forum or chat' },
  { value: 'paid', label: 'Ad' },
  { value: 'print', label: 'Print or a screen' },
] as const

/** Pages a post usually leads to, offered as you type. */
export const DESTINATIONS = [
  ['https://velairc.app/', 'Home page'],
  ['https://velairc.app/changelog', 'Changelog'],
  ['https://velairc.app/guide/', 'Guide'],
  ['https://velairc.app/about', 'About'],
  ['https://testflight.apple.com/join/kjF8sQKb', 'TestFlight'],
  ['https://apps.apple.com/app/id6844703471', 'App Store'],
  ['https://github.com/r3volution11/Vela-IRC', 'GitHub'],
] as const

export const placeLabel = (source: string): string =>
  NETWORKS.find((network) => network.source === source)?.label ?? source.charAt(0).toUpperCase() + source.slice(1).replace(/-/g, ' ')

/** A place typed by hand, such as Reddit, as a utm_source: reddit. */
export function cleanSource(raw: string): string | null {
  const source = raw.trim().toLowerCase().replace(/\s+/g, '-')
  return /^[a-z0-9](?:[a-z0-9-]{0,18}[a-z0-9])?$/.test(source) ? source : null
}

/**
 * A short link's name as typed or clicked, or null if it can't be one.
 * Capitals don't matter, and punctuation a post left on the end is dropped.
 */
export function cleanSlug(raw: string): string | null {
  const slug = raw.toLowerCase().replace(/^\/+/, '').replace(/[/.,;:!?)\]]+$/, '')
  return /^[a-z0-9](?:[a-z0-9-]{0,38}[a-z0-9])?$/.test(slug) ? slug : null
}

/** A campaign as Google Analytics should see it: lowercase, no spaces. */
export function cleanCampaign(raw: string): string | null {
  const campaign = raw.trim().toLowerCase().replace(/\s+/g, '-')
  return /^[a-z0-9._-]{0,60}$/.test(campaign) ? campaign : null
}

/**
 * Where a link may lead: Vela's own pages only, so go.velairc.app can never
 * send anyone somewhere else, even if someone got into the generator.
 */
export function cleanDestination(raw: string): string | null {
  let url: URL
  try {
    url = new URL(raw.trim())
  } catch {
    return null
  }
  if (url.protocol !== 'https:' || url.username || url.password || url.port) return null
  const path = url.pathname.toLowerCase()
  const allowed =
    url.hostname === 'velairc.app' ||
    (url.hostname === 'apps.apple.com' && /\/id6844703471\/?$/.test(path)) ||
    (url.hostname === 'testflight.apple.com' && /^\/join\/[a-z0-9]+\/?$/.test(path)) ||
    (url.hostname === 'github.com' && /^\/r3volution11\/vela-irc(\/|$)/.test(path))
  return allowed ? url.href : null
}

/**
 * The address a click goes to. Only velairc.app gets the campaign tags,
 * which its Google Analytics reads where the visitor allows it.
 */
export function target(link: { destination: string; source: string; campaign: string; medium?: string }): string {
  const url = new URL(link.destination)
  if (url.hostname !== 'velairc.app') return url.href
  if (link.source) {
    url.searchParams.set('utm_source', link.source)
    url.searchParams.set('utm_medium', link.medium || 'social')
  }
  if (link.campaign) url.searchParams.set('utm_campaign', link.campaign)
  return url.href
}

/**
 * Whether a click looks like a program: link previews (every Mastodon server
 * that receives a post fetches its links), search engines, scripts, and a
 * browser loading a page ahead of a click. The browser's name is read here
 * and forgotten.
 */
export function looksLikeBot(headers: Headers): boolean {
  if (/prefetch|preview|prerender/i.test(`${headers.get('sec-purpose') ?? ''} ${headers.get('purpose') ?? ''}`)) return true
  const agent = headers.get('user-agent') ?? ''
  if (!/^(Mozilla|Opera)\//.test(agent)) return true
  return /bot\b|bot\/|crawl|spider|preview|facebookexternalhit|embedly|slurp|headless|lighthouse|\+https?:\/\//i.test(agent)
}

/**
 * Three random letters for a link that wasn't given a name: 8,000 of them,
 * less the few nobody should post. Without vowels they don't spell words,
 * and without "l" none is mistaken for a "1" or an "i".
 */
export function randomSlug(): string {
  const letters = 'bcdfghjkmnpqrstvwxyz'
  for (;;) {
    // 240 is the last multiple of 20 in a byte, so every letter is as likely.
    const bytes = [...crypto.getRandomValues(new Uint8Array(16))].filter((byte) => byte < 240)
    const slug = bytes.slice(0, 3).map((byte) => letters[byte % letters.length]).join('')
    if (slug.length === 3 && !['fgt', 'kkk', 'kys'].includes(slug)) return slug
  }
}

/** Whether the last check says people land on an error. Sites that turn programs away (403, 429) don't count. */
export function isBroken(link: { checked: string; status: number }): boolean {
  return link.checked !== '' && (link.status === 0 || link.status === 404 || link.status === 410 || link.status >= 500)
}

/** The first day of the last so many days, today included. */
export function since(days: number, now = Date.now()): string {
  return today(new Date(now - (days - 1) * 86_400_000))
}

export function today(now = new Date()): string {
  return now.toISOString().slice(0, 10)
}
