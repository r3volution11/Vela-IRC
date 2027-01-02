// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// go.velairc.app sends each short link on its way and adds one to its total
// for the day. links.velairc.app is the private page that makes the links:
// Cloudflare Access signs people in, and without it this Worker refuses.

import { admin } from './admin.ts'
import { checkDestinations } from './check.ts'
import { HOME, cleanSlug, looksLikeBot, target, today } from './rules.ts'
import { xToken } from './networks.ts'
import { publishDue } from './publish.ts'
import type { Context, Env, Link } from './types.ts'

/** As in wrangler.jsonc. */
const EVERY_MINUTE = '* * * * *'
const ADMIN_HOST = 'links.velairc.app'

/** Never cached, so every click is counted and an edited link works at once. */
function redirect(location: string): Response {
  return new Response(null, {
    status: 302,
    headers: { Location: location, 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex' },
  })
}

async function follow(request: Request, env: Env, ctx: Context): Promise<Response> {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return new Response('Method not allowed', { status: 405, headers: { Allow: 'GET, HEAD' } })
  }
  const url = new URL(request.url)
  const slug = cleanSlug(url.pathname)
  if (!slug) return redirect(HOME)

  let link: Link | null = null
  try {
    link = await env.DB.prepare('SELECT * FROM links WHERE slug = ?').bind(slug).first<Link>()
  } catch {
    // The database being away must not leave a visitor on an error page.
  }
  if (!link || !link.enabled) return redirect(HOME)

  if (request.method === 'GET') {
    const bot = looksLikeBot(request.headers) ? 1 : 0
    // A link's QR code holds its address with ?qr, so scans can be told apart.
    const scan = !bot && url.searchParams.has('qr') ? 1 : 0
    const count = env.DB.prepare(
      `INSERT INTO clicks (slug, day, people, bots, scans) VALUES (?, ?, ?, ?, ?)
       ON CONFLICT (slug, day) DO UPDATE SET people = people + excluded.people, bots = bots + excluded.bots, scans = scans + excluded.scans`,
    ).bind(slug, today(), 1 - bot, bot, scan)
    // After the answer, so counting never slows a click or breaks one.
    ctx.waitUntil(count.run().catch(() => undefined))
  }
  return redirect(target(link))
}

export default {
  async fetch(request: Request, env: Env, ctx: Context): Promise<Response> {
    if (new URL(request.url).hostname === ADMIN_HOST) return admin(request, env, ctx)
    return follow(request, env, ctx)
  },
  /** Every minute: send the posts that are due. Once a day: see that the links and X still work. */
  async scheduled(event: { cron: string }, env: Env): Promise<void> {
    if (event.cron === EVERY_MINUTE) return publishDue(env)
    await checkDestinations(env)
    // Using the X sign-in every day keeps it alive, and shows a broken one
    // on the Accounts page before a post needs it.
    await xToken(env, 86_400_000).catch(() => undefined)
  },
}
