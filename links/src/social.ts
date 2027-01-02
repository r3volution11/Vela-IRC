// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Writing, approving and scheduling posts at links.velairc.app/posts.
// admin.ts has already checked the sign-in, and where a form came from.

import { LIMITS, postLength } from './lengths.ts'
import { ACCOUNTS, account, isSetUp, testAccount } from './networks.ts'
import { fingerprint, picturesOf, publish } from './publish.ts'
import type { Version } from './publish.ts'
import { cleanCampaign, cleanSlug } from './rules.ts'
import { accountsPage, postPage, postsPage } from './socialPages.ts'
import type { AccountState, Post, ShortLink } from './socialPages.ts'
import type { Context, Env } from './types.ts'

const NETWORK_IDS = Object.keys(ACCOUNTS)
const YEAR = 366 * 86_400_000
const PICTURE_LIMIT = 5_000_000
const go = (to: string) => new Response(null, { status: 303, headers: { Location: to } })
const missing = () => new Response('Not found', { status: 404 })
const text = (form: FormData, name: string, max: number) => String(form.get(name) ?? '').trim().slice(0, max)

/** The pages about posts, or null when the address isn't one of theirs. */
export async function social(request: Request, env: Env, ctx: Context, parts: string[], form: FormData | null): Promise<Response | null> {
  const [place, rest = '', more = ''] = parts
  const url = new URL(request.url)
  if (parts.length > 3) return null

  if (place === 'posts' && !rest) {
    if (form) return newPost(env, form)
    return postsPage(await allPosts(env), url.searchParams.get('told'))
  }
  if (place === 'picture' && /^[0-9a-f-]{36}$/.test(rest) && !more && !form) {
    const picture = await env.DB.prepare('SELECT type FROM pictures WHERE id = ?').bind(rest).first<{ type: string }>()
    const data = picture && (await env.PICTURES.get(rest, 'arrayBuffer'))
    if (!data) return missing()
    return new Response(data, { headers: { 'Content-Type': picture!.type, 'Cache-Control': 'private, max-age=86400', 'X-Content-Type-Options': 'nosniff', 'Content-Security-Policy': "default-src 'none'" } })
  }
  if (place === 'accounts') return accounts(env, url, rest, more, form)
  if (place !== 'post' || !/^\d{1,9}$/.test(rest)) return null

  const id = Number(rest)
  const post = await env.DB.prepare('SELECT * FROM posts WHERE id = ?').bind(id).first<Post>()
  if (!post) return missing()
  if (!form) return more ? missing() : show(env, post, { told: url.searchParams.get('told') })
  if (!more) return changePost(env, post, form)
  if (more === 'pictures') return changePictures(env, post, form)
  if (NETWORK_IDS.includes(more)) return changeVersion(env, ctx, post, more, form)
  return missing()
}

/** What needs the maintainer, for the front page. */
export async function needsYou(env: Env): Promise<{ posts: number; accounts: number }> {
  const found = await env.DB.prepare(
    "SELECT (SELECT COUNT(DISTINCT post) FROM versions WHERE state IN ('failed', 'unsure')) AS posts, (SELECT COUNT(*) FROM accounts WHERE problem != '') AS accounts",
  ).bind().first<{ posts: number; accounts: number }>()
  return found ?? { posts: 0, accounts: 0 }
}

async function allPosts(env: Env): Promise<{ post: Post; versions: Version[] }[]> {
  const posts = (await env.DB.prepare('SELECT * FROM posts ORDER BY id DESC').bind().all<Post>()).results
  const versions = (await env.DB.prepare('SELECT * FROM versions ORDER BY network DESC').bind().all<Version>()).results
  return posts.map((post) => ({ post, versions: versions.filter((one) => one.post === post.id) }))
}

async function newPost(env: Env, form: FormData): Promise<Response> {
  const title = text(form, 'title', 120)
  const campaign = cleanCampaign(text(form, 'campaign', 60))
  if (!title || campaign === null) return postsPage(await allPosts(env), null, title ? 'A campaign can have letters, numbers, dots and dashes.' : 'Give the post a title.')
  const made = await env.DB.prepare('INSERT INTO posts (title, campaign, created) VALUES (?, ?, ?) RETURNING id').bind(title, campaign, Date.now()).first<{ id: number }>()
  await env.DB.batch(NETWORK_IDS.map((network) => env.DB.prepare('INSERT INTO versions (post, network, edited) VALUES (?, ?, ?)').bind(made!.id, network, Date.now())))
  return go(`/post/${made!.id}`)
}

async function show(env: Env, post: Post, more: { told?: string | null; problem?: string; network?: string; typed?: string } = {}): Promise<Response> {
  const versions = (await env.DB.prepare('SELECT * FROM versions WHERE post = ? ORDER BY network DESC').bind(post.id).all<Version>()).results
  const history = (await env.DB.prepare('SELECT * FROM history WHERE post = ? ORDER BY id DESC LIMIT 40').bind(post.id).all<Version>()).results
  const links = post.campaign
    ? (await env.DB.prepare('SELECT slug, source, title FROM links WHERE campaign = ? AND enabled = 1 ORDER BY rowid DESC').bind(post.campaign).all<ShortLink>()).results
    : []
  const clicks = new Map<string, number>()
  for (const one of versions) {
    const slugs = [...new Set([...one.text.matchAll(/go\.velairc\.app\/([\w-]+)/gi)].map((found) => cleanSlug(found[1])))].filter((slug) => slug !== null)
    for (const slug of one.state === 'posted' ? slugs : []) {
      const sum = await env.DB.prepare('SELECT COALESCE(SUM(people), 0) AS n FROM clicks WHERE slug = ?').bind(slug).first<{ n: number }>()
      clicks.set(one.network, (clicks.get(one.network) ?? 0) + (sum?.n ?? 0))
    }
  }
  return postPage(post, versions, history, await picturesOf(env, post.id), links, clicks, await accountStates(env), more)
}

async function changePost(env: Env, post: Post, form: FormData): Promise<Response> {
  if (form.get('action') === 'delete') {
    // Anything on its way out, or that went out, keeps its record.
    const busy = await env.DB.prepare("SELECT post FROM versions WHERE post = ? AND state NOT IN ('draft', 'failed')").bind(post.id).first()
    if (busy) return show(env, post, { problem: 'Only a post that isn’t scheduled or posted can be deleted.' })
    const pictures = await picturesOf(env, post.id)
    await env.DB.batch([
      ...['versions', 'history', 'pictures'].map((table) => env.DB.prepare(`DELETE FROM ${table} WHERE post = ?`).bind(post.id)),
      env.DB.prepare('DELETE FROM posts WHERE id = ?').bind(post.id),
    ])
    await Promise.all(pictures.map((picture) => env.PICTURES.delete(picture.id)))
    return go('/posts?told=deleted')
  }
  const title = text(form, 'title', 120)
  const campaign = cleanCampaign(text(form, 'campaign', 60))
  if (!title) return show(env, post, { problem: 'Give the post a title.' })
  if (campaign === null) return show(env, post, { problem: 'A campaign can have letters, numbers, dots and dashes.' })
  await env.DB.prepare('UPDATE posts SET title = ?, campaign = ?, notes = ? WHERE id = ?').bind(title, campaign, text(form, 'notes', 4000), post.id).run()
  return go(`/post/${post.id}?told=saved`)
}

/** The type a picture really is, whatever its name says. */
function pictureType(data: ArrayBuffer): string | null {
  const head = new Uint8Array(data.slice(0, 12))
  const ascii = String.fromCharCode(...head)
  if (ascii.startsWith('\x89PNG')) return 'image/png'
  if (head[0] === 0xff && head[1] === 0xd8) return 'image/jpeg'
  if (ascii.startsWith('RIFF') && ascii.endsWith('WEBP')) return 'image/webp'
  return null
}

async function changePictures(env: Env, post: Post, form: FormData): Promise<Response> {
  const settled = await env.DB.prepare("SELECT post FROM versions WHERE post = ? AND state IN ('approved', 'sending')").bind(post.id).first()
  if (settled) return show(env, post, { problem: 'Unschedule the post before changing its pictures.' })
  const pictures = await picturesOf(env, post.id)
  const remove = pictures.find((picture) => picture.id === form.get('remove'))
  if (remove) {
    await env.DB.prepare('DELETE FROM pictures WHERE id = ?').bind(remove.id).run()
    await env.PICTURES.delete(remove.id)
    return go(`/post/${post.id}?told=saved`)
  }
  for (const picture of pictures) {
    if (form.has(`alt-${picture.id}`)) await env.DB.prepare('UPDATE pictures SET alt = ? WHERE id = ?').bind(text(form, `alt-${picture.id}`, 1000), picture.id).run()
  }
  const file = form.get('file')
  if (file && typeof file !== 'string' && file.size) {
    if (pictures.length >= 4) return show(env, post, { problem: 'A post can have four pictures.' })
    if (file.size > PICTURE_LIMIT) return show(env, post, { problem: 'That picture is over 5 MB, the most X takes.' })
    const data = await file.arrayBuffer()
    const type = pictureType(data)
    if (!type) return show(env, post, { problem: 'Pictures can be PNG, JPEG or WebP.' })
    const id = crypto.randomUUID()
    await env.PICTURES.put(id, data)
    await env.DB.prepare('INSERT INTO pictures (id, post, type, alt, added) VALUES (?, ?, ?, ?, ?)').bind(id, post.id, type, text(form, 'alt', 1000), Date.now()).run()
  }
  return go(`/post/${post.id}?told=saved`)
}

async function changeVersion(env: Env, ctx: Context, post: Post, network: string, form: FormData): Promise<Response> {
  const label = ACCOUNTS[network].label
  const now = Date.now()
  const action = form.get('action')
  const back = (told: string) => go(`/post/${post.id}?told=${told}#${network}`)
  const only = (sql: string, ...values: unknown[]) => env.DB.prepare(`UPDATE versions SET ${sql}`).bind(...values, post.id, network).run()

  if (action === 'unschedule') {
    await only("state = 'draft', approved = '', due = 0 WHERE post = ? AND network = ? AND state = 'approved'")
    return back('unscheduled')
  }
  if (action === 'was-posted') {
    await only("state = 'posted', problem = '', posted = claimed, url = ? WHERE post = ? AND network = ? AND state = 'unsure'", ACCOUNTS[network].page)
    return back('saved')
  }
  if (action === 'not-posted') {
    await only("state = 'draft', problem = '', due = 0 WHERE post = ? AND network = ? AND state = 'unsure'")
    return back('saved')
  }
  const { auto, page } = ACCOUNTS[network]
  if (action === 'undo' && !auto) {
    await only("state = 'draft', posted = 0, url = '' WHERE post = ? AND network = ? AND state = 'posted'")
    return back('saved')
  }
  if (action !== 'save' && !(auto ? ['schedule', 'now'] : ['by-hand']).includes(String(action))) return missing()

  // Approving covers what was on the screen, so what was typed is saved first,
  // and only over the version it was typed from.
  const typed = text(form, 'text', 5000).replace(/\r\n/g, '\n')
  const no = (problem: string) => show(env, post, { problem: `${label}: ${problem}`, network, typed })
  const saved = await env.DB.prepare(
    `UPDATE versions SET text = ?, rev = rev + 1, editor = CASE WHEN text = ? THEN editor ELSE 'you' END, edited = CASE WHEN text = ? THEN edited ELSE ? END,
       state = 'draft', problem = '', approved = ''
     WHERE post = ? AND network = ? AND rev = ? AND state IN ('draft', 'failed') RETURNING rev`,
  ).bind(typed, typed, typed, now, post.id, network, Number(form.get('rev'))).first<{ rev: number }>()
  if (!saved) return no('this changed somewhere else since you opened it, so nothing was saved. What you typed is still here; compare it with Earlier Versions, then save again.')
  if (action === 'save') return back('saved')
  if (action === 'by-hand') {
    if (!typed) return no('there’s nothing here to have posted.')
    const where = text(form, 'url', 300).replace(/[?#].*$/, '')
    if (where && !new RegExp(`^https://(?:www\\.)?(?:x|twitter)\\.com/${ACCOUNTS[network].handle}/status/\\d+/?$`, 'i').test(where)) return no(`that isn’t the address of a post by @${ACCOUNTS[network].handle}. The text is saved.`)
    await only("state = 'posted', posted = ?, url = ? WHERE post = ? AND network = ? AND state = 'draft'", now, where || page)
    return back('saved')
  }

  const length = postLength(typed, network)
  const pictures = await picturesOf(env, post.id)
  if (!typed) return no('there’s nothing to post yet.')
  if (length > LIMITS[network]) return no(`it’s ${length - LIMITS[network]} over the limit. It’s saved, but not approved.`)
  if (pictures.some((picture) => !picture.alt)) return no('describe each picture first, for people who can’t see it. The text is saved.')
  const known = await account(env, network)
  if (!isSetUp(env, network) || !known?.handle) return no(`connect ${label} on the Accounts page first. The text is saved.`)
  const due = action === 'now' ? now : Number(form.get('at'))
  if (!Number.isFinite(due) || due < now || due > now + YEAR) return no('pick a time that’s still to come. The text is saved.')

  const approved = await env.DB.prepare(
    "UPDATE versions SET state = 'approved', approved = ?, due = ? WHERE post = ? AND network = ? AND rev = ? AND state = 'draft' RETURNING rev",
  ).bind(fingerprint(typed, pictures), due, post.id, network, saved.rev).first()
  if (!approved) return no('this changed just now, so it wasn’t approved. Look at it again.')
  if (action === 'schedule') return back('scheduled')
  // Finished even if the browser goes away while it's being sent.
  const sending = publish(env, post.id, network, now)
  ctx.waitUntil(sending)
  await sending
  return back('tried')
}

async function accountStates(env: Env): Promise<AccountState[]> {
  return Promise.all(
    NETWORK_IDS.filter((network) => ACCOUNTS[network].auto).map(async (network) => {
      const known = await account(env, network)
      return { network, setUp: isSetUp(env, network), handle: known?.handle ?? '', problem: known?.problem ?? '' }
    }),
  )
}

async function accounts(env: Env, url: URL, rest: string, more: string, form: FormData | null): Promise<Response> {
  if (!rest && !form) return accountsPage(await accountStates(env), url.searchParams.get('told'))
  if (rest !== 'mastodon' || more !== 'test' || !form) return missing()
  if (isSetUp(env, rest)) await testAccount(env)
  return go('/accounts?told=tested')
}
