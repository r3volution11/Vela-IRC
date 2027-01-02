// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// The private page at links.velairc.app: make links, find them again, change
// where they lead, retire them, and see their clicks. pages.ts draws it.

import { SCRIPT } from './assets.ts'
import { LENGTH_SCRIPT } from './lengths.ts'
import { needsYou, social } from './social.ts'
import { checkDestinations } from './check.ts'
import { campaignsPage, linkPage, listPage, newPage } from './pages.ts'
import type { Filters, Row } from './pages.ts'
import { MEDIUMS, NETWORKS, cleanCampaign, cleanDestination, cleanSlug, cleanSource, isBroken, randomSlug, since, today } from './rules.ts'
import { renderSVG } from './vendor/uqr.mjs'
import type { Context, Env, Link } from './types.ts'

const text = (form: FormData, name: string, max = 200) => String(form.get(name) ?? '').trim().slice(0, max)
const go = (to: string) => new Response(null, { status: 303, headers: { Location: to } })
const missing = () => new Response('Not found', { status: 404 })
const NOT_VELA = 'That address isn’t one of Vela’s: use velairc.app, Vela’s App Store page, a TestFlight link or its GitHub repository.'

export async function admin(request: Request, env: Env, ctx: Context): Promise<Response> {
  if (!ctx.access) return new Response('Sign in with Cloudflare Access first.', { status: 403 })
  const url = new URL(request.url)
  const [, place, rest = '', ...more] = url.pathname.split('/')
  const isSocial = ['posts', 'post', 'picture', 'accounts'].includes(place)
  if (more.length && !isSocial) return missing()
  const slug = place === 'link' ? cleanSlug(rest) : null

  if (request.method === 'POST') {
    // Another site can't submit these forms with the maintainer's sign-in.
    if (request.headers.get('origin') !== url.origin) return new Response('Wrong origin', { status: 403 })
    const form = await request.formData()
    if (isSocial) return (await social(request, env, ctx, [place, rest, ...more], form)) ?? missing()
    if (place === 'new' && !rest) return create(env, form)
    if (slug) return change(env, form, slug)
    if (place === 'check' && !rest) {
      await checkDestinations(env)
      return go('/?told=checked')
    }
    if (!place) return bulk(env, form)
    return missing()
  }
  if (request.method !== 'GET') return new Response('Method not allowed', { status: 405, headers: { Allow: 'GET, POST' } })

  if (isSocial) return (await social(request, env, ctx, [place, rest, ...more], null)) ?? missing()
  if (!place) {
    const filters = readFilters(url.searchParams)
    const all = await rows(env, filters.days)
    return listPage(choose(all, filters), all, filters, url.searchParams, await needsYou(env))
  }
  if (slug) {
    const filters = readFilters(url.searchParams)
    const link = (await rows(env, filters.days, slug))[0]
    return link ? linkPage(link, await days(env, slug, filters.days, link.created), filters.days, { told: url.searchParams.get('told') }) : missing()
  }
  if (place === 'qr' && rest.endsWith('.svg')) {
    const name = cleanSlug(rest.slice(0, -4))
    return name
      ? new Response(renderSVG(`https://go.velairc.app/${name}?qr`, { ecc: 'M', border: 4 }), {
          headers: { 'Content-Type': 'image/svg+xml', 'Cache-Control': 'private, max-age=3600', 'X-Content-Type-Options': 'nosniff' },
        })
      : missing()
  }
  if (rest) return missing()
  if (place === 'new') {
    const from = cleanSlug(url.searchParams.get('from') ?? '')
    const like = from ? await env.DB.prepare('SELECT * FROM links WHERE slug = ?').bind(from).first<Link>() : null
    const form = new FormData()
    if (like) {
      for (const key of ['destination', 'title', 'campaign', 'notes', 'medium'] as const) form.set(key, like[key])
      if (NETWORKS.some((network) => network.source === like.source)) form.set('network', like.source)
      else form.set('place', like.source)
    }
    // A post's page asks for links in its campaign.
    const asked = ['campaign', 'title'].filter((key) => !like && url.searchParams.has(key))
    for (const key of asked) form.set(key, url.searchParams.get(key)!)
    if (asked.length) for (const network of NETWORKS) form.append('network', network.source)
    return newPage(await campaigns(env), like || asked.length ? form : undefined)
  }
  if (place === 'campaigns') {
    const filters = readFilters(url.searchParams)
    return campaignsPage(await rows(env, filters.days), filters.days)
  }
  if (place === 'links.csv') {
    const filters = readFilters(url.searchParams)
    return csv(choose(await rows(env, filters.days), filters), filters.days)
  }
  if (place === 'app.js') return new Response(`{${LENGTH_SCRIPT}${SCRIPT}}`, { headers: { 'Content-Type': 'text/javascript; charset=utf-8', 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'private, no-cache' } })
  return missing()
}

function readFilters(query: URLSearchParams): Filters {
  const days = Number(query.get('days') ?? 30)
  const show = query.get('show') ?? ''
  return {
    q: (query.get('q') ?? '').trim(),
    campaign: query.get('campaign') ?? '',
    place: query.get('place') ?? '',
    show: ['retired', 'broken', 'all'].includes(show) ? show : '',
    sort: query.get('sort') === 'clicks' ? 'clicks' : '',
    days: [7, 30, 90, 0].includes(days) ? days : 30,
  }
}

/** Every link with its clicks in the last so many days (0 is all), the same stretch before, and ever. */
async function rows(env: Env, days: number, slug = ''): Promise<Row[]> {
  const from = days ? since(days) : ''
  const before = days ? since(days * 2) : ''
  const { results } = await env.DB.prepare(
    `SELECT links.*,
       COALESCE(SUM(CASE WHEN day >= ? THEN people END), 0) AS period,
       COALESCE(SUM(CASE WHEN day >= ? AND day < ? THEN people END), 0) AS previous,
       COALESCE(SUM(CASE WHEN day >= ? THEN scans END), 0) AS scans,
       COALESCE(SUM(people), 0) AS total,
       COALESCE(SUM(bots), 0) AS bots
     FROM links LEFT JOIN clicks USING (slug)
     WHERE ? = '' OR links.slug = ?
     GROUP BY links.slug ORDER BY links.rowid DESC`,
  ).bind(from, before, from, from, slug, slug).all<Row>()
  return results
}

function choose(all: Row[], filters: Filters): Row[] {
  const words = filters.q.toLowerCase().replace('https://', '').replace('go.velairc.app/', '').split(/\s+/).filter(Boolean)
  const found = all.filter((link) => {
    if (filters.show === '' && !link.enabled) return false
    if (filters.show === 'retired' && link.enabled) return false
    if (filters.show === 'broken' && !(link.enabled && isBroken(link))) return false
    if (filters.campaign && link.campaign !== filters.campaign) return false
    if (filters.place && link.source !== filters.place) return false
    const about = `${link.slug} ${link.title} ${link.notes} ${link.campaign} ${link.source} ${link.destination}`.toLowerCase()
    return words.every((word) => about.includes(word))
  })
  return filters.sort === 'clicks' ? found.sort((a, b) => b.period - a.period) : found
}

/** Clicks for each day, the days without any included. */
async function days(env: Env, slug: string, count: number, created: string): Promise<{ day: string; people: number; scans: number }[]> {
  const span = Math.round((Date.parse(today()) - Date.parse(created)) / 86_400_000) + 1
  const from = since(count || Math.max(span, 7))
  const { results } = await env.DB.prepare('SELECT day, people, scans FROM clicks WHERE slug = ? AND day >= ? ORDER BY day')
    .bind(slug, from)
    .all<{ day: string; people: number; scans: number }>()
  const found = new Map(results.map((one) => [one.day, one]))
  return Array.from({ length: count || Math.max(span, 7) }, (_, i) => {
    const day = today(new Date(Date.parse(from) + i * 86_400_000))
    return found.get(day) ?? { day, people: 0, scans: 0 }
  })
}

async function campaigns(env: Env): Promise<string[]> {
  const { results } = await env.DB.prepare("SELECT campaign FROM links WHERE campaign != '' GROUP BY campaign ORDER BY MAX(rowid) DESC").bind().all<{ campaign: string }>()
  return results.map((one) => one.campaign)
}

/** The fields a new link and a changed one share, or what's wrong with them. */
function details(form: FormData) {
  const destination = cleanDestination(text(form, 'destination', 2000))
  if (!destination) return NOT_VELA
  const campaign = cleanCampaign(text(form, 'campaign'))
  if (campaign === null) return 'A campaign can have letters, numbers, dots and dashes.'
  const medium = MEDIUMS.find((one) => one.value === form.get('medium'))?.value ?? 'social'
  return { destination, campaign, medium, title: text(form, 'title', 120), notes: text(form, 'notes', 2000) }
}

async function create(env: Env, form: FormData): Promise<Response> {
  const problem = async (what: string) => newPage(await campaigns(env), form, what)
  const given = details(form)
  if (typeof given === 'string') return problem(given)
  const typed = form.has('random') ? '' : text(form, 'name')
  const name = cleanSlug(typed)
  if (typed && !name) return problem('A name can have up to 40 letters, numbers and dashes.')
  const places: { source: string; ending: string }[] = NETWORKS.filter((network) => form.getAll('network').includes(network.source))
  const other = text(form, 'place')
  if (other) {
    const source = cleanSource(other)
    if (!source) return problem('The other place can have up to 20 letters, numbers and dashes.')
    const known = NETWORKS.find((network) => network.source === source)
    if (!places.some((one) => one.source === source)) places.push(known ?? { source, ending: source })
  }

  const isTaken = async (slug: string) =>
    (await env.DB.prepare('SELECT slug FROM links WHERE slug = ?').bind(slug).first()) !== null
  const wanted: { slug: string; source: string }[] = []
  for (const place of places.length ? places : [null]) {
    let slug: string | null
    if (name) {
      slug = place ? cleanSlug(`${name}-${place.ending}`) : name
    } else {
      // Each place gets letters of its own, so a random link needs no ending.
      let tries = 0
      do slug = randomSlug()
      while (++tries < 40 && (wanted.some((link) => link.slug === slug) || (await isTaken(slug))))
    }
    if (!slug) return problem('That name is too long.')
    wanted.push({ slug, source: place?.source ?? '' })
  }
  for (const { slug } of wanted) {
    // A name is never used twice: old posts still have the first one.
    if (await isTaken(slug)) return problem(`go.velairc.app/${slug} already exists. Pick another name, or change that link instead.`)
  }
  await env.DB.batch(
    wanted.map(({ slug, source }) =>
      env.DB.prepare('INSERT INTO links (slug, destination, source, campaign, created, title, notes, medium) VALUES (?, ?, ?, ?, ?, ?, ?, ?)').bind(
        slug, given.destination, source, given.campaign, today(), given.title, given.notes, given.medium,
      ),
    ),
  )
  return go(`/?${new URLSearchParams(wanted.map(({ slug }) => ['made', slug]))}`)
}

async function change(env: Env, form: FormData, slug: string): Promise<Response> {
  const link = (await rows(env, 30, slug))[0]
  if (!link) return missing()
  const action = form.get('action')
  if (action === 'retire' || action === 'restore') {
    await env.DB.prepare('UPDATE links SET enabled = ? WHERE slug = ?').bind(action === 'restore' ? 1 : 0, slug).run()
    return go(`/link/${slug}?told=${action}d`)
  }
  if (action === 'delete') {
    // Only a link nothing has ever opened can go, in the same statement, so a
    // click arriving now keeps it.
    await env.DB.prepare('DELETE FROM links WHERE slug = ? AND slug NOT IN (SELECT slug FROM clicks)').bind(slug).run()
    const kept = await env.DB.prepare('SELECT slug FROM links WHERE slug = ?').bind(slug).first()
    return go(kept ? `/link/${slug}?told=used` : '/?told=deleted')
  }
  const given = details(form)
  if (typeof given === 'string') return linkPage(link, await days(env, slug, 30, link.created), 30, { problem: given, form })
  await env.DB.prepare(
    `UPDATE links SET destination = ?, campaign = ?, medium = ?, title = ?, notes = ?,
       status = CASE WHEN destination = ? THEN status ELSE 0 END, checked = CASE WHEN destination = ? THEN checked ELSE '' END
     WHERE slug = ?`,
  ).bind(given.destination, given.campaign, given.medium, given.title, given.notes, given.destination, given.destination, slug).run()
  return go(`/link/${slug}?told=saved`)
}

async function bulk(env: Env, form: FormData): Promise<Response> {
  const enabled = form.get('action') === 'restore' ? 1 : form.get('action') === 'retire' ? 0 : null
  const slugs = form.getAll('slug').map((one) => cleanSlug(String(one))).filter((one) => one !== null)
  if (enabled === null || !slugs.length) return go('/?told=none')
  await env.DB.batch(slugs.map((slug) => env.DB.prepare('UPDATE links SET enabled = ? WHERE slug = ?').bind(enabled, slug)))
  return go(`/?told=${enabled ? 'restored' : 'retired'}`)
}

function csv(links: Row[], days: number): Response {
  // A quote before =, +, - and @ keeps a spreadsheet from running a cell.
  const cell = (value: unknown) => `"${String(value).replace(/^[=+\-@]/, "'$&").replace(/"/g, '""')}"`
  const head = ['Short link', 'Title', 'Place', 'Kind', 'Campaign', 'Goes to', 'Created', 'In use', days ? `Clicks, last ${days} days` : 'Clicks', 'QR scans in them', 'Clicks ever', 'Bots ever', 'Notes']
  const lines = links.map((link) => [`https://go.velairc.app/${link.slug}`, link.title, link.source, link.medium, link.campaign, link.destination, link.created, link.enabled ? 'Yes' : 'No', link.period, link.scans, link.total, link.bots, link.notes])
  return new Response('\uFEFF' + [head, ...lines].map((line) => line.map(cell).join(',')).join('\r\n'), {
    headers: { 'Content-Type': 'text/csv; charset=utf-8', 'Content-Disposition': `attachment; filename="vela-links-${today()}.csv"`, 'Cache-Control': 'no-store' },
  })
}
