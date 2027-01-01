// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// The private page at links.velairc.app: make links, change where they lead,
// turn them off, and see their clicks. Plain forms, no scripts.

import { NETWORKS, cleanCampaign, cleanDestination, cleanSlug, randomSlug, today } from './rules.ts'
import type { Context, Env, Link } from './types.ts'

interface Row extends Link {
  week: number
  month: number
  total: number
  bots: number
}

const escape = (text: unknown): string =>
  String(text).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)

export async function admin(request: Request, env: Env, ctx: Context): Promise<Response> {
  if (!ctx.access) return new Response('Sign in with Cloudflare Access first.', { status: 403 })
  const url = new URL(request.url)
  if (url.pathname !== '/') return new Response('Not found', { status: 404 })

  if (request.method === 'GET') return page(env, { made: url.searchParams.getAll('made') })
  if (request.method !== 'POST') return new Response('Method not allowed', { status: 405, headers: { Allow: 'GET, POST' } })
  // Another site can't submit these forms with the maintainer's sign-in.
  if (request.headers.get('origin') !== url.origin) return new Response('Wrong origin', { status: 403 })

  const form = await request.formData()
  const result = form.get('action') === 'change' ? await change(env, form) : await create(env, form)
  if (typeof result === 'string') return page(env, { problem: result, form })
  const made = new URLSearchParams(result.map((slug) => ['made', slug]))
  return new Response(null, { status: 303, headers: { Location: result.length ? `/?${made}` : '/' } })
}

/** The names of the new links, or what's wrong as a sentence. */
async function create(env: Env, form: FormData): Promise<string[] | string> {
  const destination = cleanDestination(String(form.get('destination') ?? ''))
  if (!destination) return 'That address isn’t one of Vela’s: use velairc.app, Vela’s App Store page, a TestFlight link or its GitHub repository.'
  const campaign = cleanCampaign(String(form.get('campaign') ?? ''))
  if (campaign === null) return 'A campaign can have letters, numbers, dots and dashes.'
  const typed = form.has('random') ? '' : String(form.get('name') ?? '').trim()
  const name = cleanSlug(typed)
  if (typed && !name) return 'A name can have up to 40 letters, numbers and dashes.'
  const isTaken = async (slug: string) =>
    (await env.DB.prepare('SELECT slug FROM links WHERE slug = ?').bind(slug).first()) !== null

  const chosen = NETWORKS.filter((network) => form.getAll('network').includes(network.source))
  const wanted: { slug: string; source: string }[] = []
  for (const network of chosen.length ? chosen : [null]) {
    let slug: string | null
    if (name) {
      slug = network ? cleanSlug(`${name}-${network.ending}`) : name
    } else {
      // Each network gets letters of its own, so a random link needs no ending.
      let tries = 0
      do slug = randomSlug()
      while (++tries < 40 && (wanted.some((link) => link.slug === slug) || (await isTaken(slug))))
    }
    if (!slug) return 'That name is too long.'
    wanted.push({ slug, source: network?.source ?? '' })
  }
  for (const { slug } of wanted) {
    // A name is never used twice: old posts still have the first one.
    if (await isTaken(slug)) return `go.velairc.app/${slug} already exists. Pick another name, or change that link below.`
  }
  await env.DB.batch(
    wanted.map(({ slug, source }) =>
      env.DB.prepare('INSERT INTO links (slug, destination, source, campaign, created) VALUES (?, ?, ?, ?, ?)').bind(
        slug, destination, source, campaign, today(),
      ),
    ),
  )
  return wanted.map(({ slug }) => slug)
}

async function change(env: Env, form: FormData): Promise<string[] | string> {
  const destination = cleanDestination(String(form.get('destination') ?? ''))
  if (!destination) return 'The link wasn’t changed: that address isn’t one of Vela’s.'
  await env.DB.prepare('UPDATE links SET destination = ?, enabled = ? WHERE slug = ?')
    .bind(destination, form.get('enabled') ? 1 : 0, String(form.get('slug') ?? ''))
    .run()
  return []
}

async function page(env: Env, { problem = '', form, made = [] }: { problem?: string; form?: FormData; made?: string[] }): Promise<Response> {
  const since = (days: number) => today(new Date(Date.now() - (days - 1) * 86_400_000))
  const { results } = await env.DB.prepare(
    `SELECT links.*,
       COALESCE(SUM(CASE WHEN day >= ? THEN people END), 0) AS week,
       COALESCE(SUM(CASE WHEN day >= ? THEN people END), 0) AS month,
       COALESCE(SUM(people), 0) AS total,
       COALESCE(SUM(bots), 0) AS bots
     FROM links LEFT JOIN clicks USING (slug)
     GROUP BY links.slug ORDER BY links.rowid DESC`,
  ).bind(since(7), since(30)).all<Row>()

  // Only links that exist, so an address can't put words on this page.
  const fresh = results.filter((link) => made.includes(link.slug)).reverse()
  const creating = form && form.get('action') !== 'change'
  const kept = (name: string) => escape(creating ? (form.get(name) ?? '') : '')
  const checked = (source: string) => (!creating || form.getAll('network').includes(source) ? ' checked' : '')

  const html = `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Vela Links</title>
<style>
  :root { color-scheme: dark; }
  body { margin: 0 auto; max-width: 1080px; padding: 32px 20px; background: #222634; color: #d4deef; font: 16px/1.5 system-ui; }
  h1, h2 { color: #eeffff; }
  form.new { display: grid; gap: 16px; max-width: 560px; }
  label, legend { font-weight: 600; }
  input[type=text], input[type=url] { box-sizing: border-box; width: 100%; padding: 8px 10px; border: 1px solid #858fac; border-radius: 8px; background: #222738; color: #d4deef; font: inherit; }
  fieldset { border: 0; margin: 0; padding: 0; }
  fieldset label { margin-right: 20px; font-weight: 400; }
  button { padding: 8px 16px; border: 0; border-radius: 8px; background: #1ac3ff; color: #07151e; font: inherit; font-weight: 600; }
  :focus-visible { outline: 2px solid #1ac3ff; outline-offset: 2px; }
  small { display: block; color: #a5afce; font-weight: 400; }
  .problem, .made { padding: 12px 16px; border: 1px solid #ff5370; border-radius: 8px; }
  .made { border-color: #1ac3ff; }
  .scroll { overflow-x: auto; }
  table { width: 100%; border-collapse: collapse; }
  th, td { padding: 10px 12px 10px 0; border-bottom: 1px solid #353c52; text-align: left; vertical-align: top; }
  td.n, th.n { text-align: right; font-variant-numeric: tabular-nums; }
  td form { display: flex; gap: 10px; align-items: center; min-width: 420px; }
  td label { white-space: nowrap; font-weight: 400; }
  code { user-select: all; }
</style>
<h1>Vela Links</h1>
${problem ? `<p class="problem" role="alert">${escape(problem)}</p>` : ''}
${fresh.length ? `<div class="made" role="status"><strong>Created</strong>${fresh.map((link) => `<br><code>https://go.velairc.app/${escape(link.slug)}</code>${link.source ? ` for ${escape(networkLabel(link))}` : ''}`).join('')}</div>` : ''}
<h2>New Link</h2>
<form class="new" method="post">
  <input type="hidden" name="action" value="create">
  <label>Where it goes<input type="url" name="destination" required placeholder="https://velairc.app/" value="${kept('destination')}"></label>
  <label>Name<small>The part after go.velairc.app/. Only for a link you name yourself.</small><input type="text" name="name" maxlength="38" autocapitalize="none" autocomplete="off" value="${kept('name')}"></label>
  <fieldset><legend>Posted on</legend>
    ${NETWORKS.map((n) => `<label><input type="checkbox" name="network" value="${n.source}"${checked(n.source)}> ${n.label}</label>`).join('\n    ')}
    <small>One link for each, ending in ${NETWORKS.map((n) => `-${n.ending}`).join(' or ')}. Random links get different letters instead. With none checked, one plain link.</small>
  </fieldset>
  <label>Campaign<small>For Google Analytics, such as 2.7-release.</small><input type="text" name="campaign" maxlength="60" autocapitalize="none" autocomplete="off" value="${kept('campaign')}"></label>
  <div><button>Create</button> <button name="random" value="1">Create Random Link</button>
    <small>A random link is three letters, such as go.velairc.app/kzt.</small></div>
</form>
<h2>Links</h2>
${results.length ? `<div class="scroll" tabindex="0" role="region" aria-label="Links"><table>
<thead><tr><th>Link<th class="n">7 days<th class="n">30 days<th class="n">All<th class="n">Bots<th>Goes to</tr></thead>
<tbody>${results.map(row).join('\n')}</tbody></table></div>
<p><small>Clicks are totals, so one person clicking twice counts twice. Days are in UTC.</small></p>` : '<p>No links yet.</p>'}
</html>`
  return new Response(html, {
    status: problem ? 400 : 200,
    headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'same-origin',
    },
  })
}

const networkLabel = (link: Link) => NETWORKS.find((network) => network.source === link.source)?.label ?? link.source

function row(link: Row): string {
  const slug = escape(link.slug)
  return `<tr><td><code>https://go.velairc.app/${slug}</code><small>${escape([networkLabel(link), link.campaign, link.created].filter(Boolean).join(' · '))}${link.enabled ? '' : ' · Off'}</small></td>
<td class="n">${link.week}</td><td class="n">${link.month}</td><td class="n">${link.total}</td><td class="n">${link.bots}</td>
<td><form method="post"><input type="hidden" name="action" value="change"><input type="hidden" name="slug" value="${slug}">
<input type="url" name="destination" required aria-label="Where ${slug} goes" value="${escape(link.destination)}">
<label><input type="checkbox" name="enabled" aria-label="${slug} is on"${link.enabled ? ' checked' : ''}> On</label>
<button aria-label="Save ${slug}">Save</button></form></td></tr>`
}
