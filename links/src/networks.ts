// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Talking to X and Mastodon. Each account is checked by name, so a browser
// signed in to somebody's own account can't make Vela's posts go there.

import type { Env } from './types.ts'

export const ACCOUNTS: Record<string, { label: string; handle: string; page: string }> = {
  x: { label: 'X', handle: 'VelaIRCApp', page: 'https://x.com/VelaIRCApp' },
  mastodon: { label: 'Mastodon', handle: 'VelaIRC', page: 'https://mastodon.social/@VelaIRC' },
}
const MASTODON = 'https://mastodon.social'
const X = 'https://api.x.com/2'
export const X_CALLBACK = 'https://links.velairc.app/accounts/x/callback'
const X_SCOPES = 'tweet.read tweet.write users.read media offline.access'

export interface Picture { id: string; type: string; alt: string }
export interface Sent { id: string; url: string }

/** The network said no, or was never asked: nothing was posted. */
export class Refused extends Error {}
/** No clear answer after asking: it may have been posted, so never ask again. */
export class Unsure extends Error {}

interface Account { network: string; handle: string; tokens: string; expires: number; lease: number; state: string; verifier: string; started: number; problem: string }

export const account = (env: Env, network: string) =>
  env.DB.prepare('SELECT * FROM accounts WHERE network = ?').bind(network).first<Account>()

export const isSetUp = (env: Env, network: string): boolean =>
  network === 'x' ? Boolean(env.X_CLIENT_ID && env.X_CLIENT_SECRET) : Boolean(env.MASTODON_TOKEN)

const wait = (ms: number) => new Promise((done) => setTimeout(done, ms))

/** What a refusal says, short enough for the page and never a whole response. */
async function reason(response: Response): Promise<string> {
  let said = ''
  try {
    const body = (await response.json()) as Record<string, unknown>
    said = String(body.detail ?? body.error_description ?? body.error ?? body.title ?? '').slice(0, 200)
  } catch {
    // An error page instead of an answer: the status has to do.
  }
  return said ? `${said} (${response.status})` : `error ${response.status}`
}

async function ask(url: string, init: RequestInit): Promise<Response> {
  return fetch(url, { ...init, signal: AbortSignal.timeout(25_000) })
}

// MARK: The X sign-in

const bytes = (text: string) => new TextEncoder().encode(text)
const base64 = (buffer: ArrayBuffer | Uint8Array) => btoa(String.fromCharCode(...new Uint8Array(buffer)))
const base64url = (buffer: ArrayBuffer | Uint8Array) => base64(buffer).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')

async function key(env: Env): Promise<CryptoKey> {
  const hash = await crypto.subtle.digest('SHA-256', bytes(`vela-links ${env.X_CLIENT_SECRET}`))
  return crypto.subtle.importKey('raw', hash, 'AES-GCM', false, ['encrypt', 'decrypt'])
}

/** The database can be read from a terminal, so the sign-in isn't kept there as it is. */
async function seal(env: Env, text: string): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12))
  return `${base64(iv)}.${base64(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await key(env), bytes(text)))}`
}

async function open(env: Env, sealed: string): Promise<string> {
  const [iv, data] = sealed.split('.').map((part) => Uint8Array.from(atob(part), (c) => c.charCodeAt(0)))
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, await key(env), data))
}

/** Where to send the maintainer to sign in to X. */
export async function startX(env: Env): Promise<string> {
  const state = base64url(crypto.getRandomValues(new Uint8Array(24)))
  const verifier = base64url(crypto.getRandomValues(new Uint8Array(48)))
  await env.DB.prepare("UPDATE accounts SET state = ?, verifier = ?, started = ? WHERE network = 'x'").bind(state, verifier, Date.now()).run()
  const url = new URL('https://x.com/i/oauth2/authorize')
  url.search = new URLSearchParams({
    response_type: 'code', client_id: env.X_CLIENT_ID!, redirect_uri: X_CALLBACK, scope: X_SCOPES, state,
    code_challenge: base64url(await crypto.subtle.digest('SHA-256', bytes(verifier))), code_challenge_method: 'S256',
  }).toString().replace(/\+/g, '%20')
  return url.href
}

async function tokens(env: Env, fields: Record<string, string>): Promise<{ access: string; refresh: string; expires: number }> {
  const response = await ask(`${X}/oauth2/token`, {
    method: 'POST',
    headers: { Authorization: `Basic ${btoa(`${env.X_CLIENT_ID}:${env.X_CLIENT_SECRET}`)}`, 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(fields),
  })
  if (!response.ok) throw new Refused(await reason(response))
  const body = (await response.json()) as { access_token: string; refresh_token?: string; expires_in?: number }
  return { access: body.access_token, refresh: body.refresh_token ?? fields.refresh_token ?? '', expires: Date.now() + (body.expires_in ?? 7200) * 1000 }
}

/** X sent the maintainer back: finish the sign-in, if it's Vela's account. */
export async function finishX(env: Env, query: URLSearchParams): Promise<string | null> {
  const known = await account(env, 'x')
  const code = query.get('code')
  if (!known?.state || query.get('state') !== known.state || Date.now() - known.started > 600_000) return 'That sign-in was too old or didn’t start here. Try again.'
  await env.DB.prepare("UPDATE accounts SET state = '', verifier = '' WHERE network = 'x'").bind().run()
  if (!code) return 'X didn’t connect.'
  try {
    const got = await tokens(env, { grant_type: 'authorization_code', code, redirect_uri: X_CALLBACK, code_verifier: known.verifier })
    const handle = await xName(got.access)
    if (handle.toLowerCase() !== ACCOUNTS.x.handle.toLowerCase()) return `That was @${handle}. Switch to @${ACCOUNTS.x.handle} on x.com, then connect again.`
    await env.DB.prepare("UPDATE accounts SET handle = ?, tokens = ?, expires = ?, lease = 0, problem = '' WHERE network = 'x'")
      .bind(handle, await seal(env, JSON.stringify(got)), got.expires).run()
    return null
  } catch (error) {
    return `X didn’t connect: ${error instanceof Refused ? error.message : 'it didn’t answer'}.`
  }
}

async function xName(access: string): Promise<string> {
  const response = await ask(`${X}/users/me`, { headers: { Authorization: `Bearer ${access}` } })
  if (!response.ok) throw new Refused(await reason(response))
  return ((await response.json()) as { data: { username: string } }).data.username
}

/**
 * A token that works now. X hands out a new refresh token with each use of the
 * old one, so only one request may renew it at a time: the one with the lease.
 */
export async function xToken(env: Env, renewBefore = 120_000): Promise<string> {
  for (let tries = 0; tries < 6; tries++) {
    const known = await account(env, 'x')
    if (!known?.tokens) throw new Refused('X isn’t connected')
    const have = JSON.parse(await open(env, known.tokens)) as { access: string; refresh: string }
    const now = Date.now()
    if (known.expires > now + renewBefore) return have.access
    const mine = await env.DB.prepare("UPDATE accounts SET lease = ? WHERE network = 'x' AND lease < ? AND tokens = ? RETURNING network")
      .bind(now, now - 60_000, known.tokens).first()
    if (!mine) {
      await wait(1500)
      continue
    }
    try {
      const got = await tokens(env, { grant_type: 'refresh_token', refresh_token: have.refresh })
      await env.DB.prepare("UPDATE accounts SET tokens = ?, expires = ?, lease = 0, problem = '' WHERE network = 'x'")
        .bind(await seal(env, JSON.stringify(got)), got.expires).run()
      return got.access
    } catch (error) {
      const why = error instanceof Refused ? error.message : 'it didn’t answer'
      await env.DB.prepare("UPDATE accounts SET lease = 0, problem = ? WHERE network = 'x'").bind(`X wouldn’t renew the sign-in: ${why}.`).run()
      throw new Refused(`X wouldn’t renew the sign-in: ${why}`)
    }
  }
  throw new Refused('X’s sign-in was busy')
}

/** Asks a network who we are, and keeps the answer. Null when it's Vela's account. */
export async function testAccount(env: Env, network: string): Promise<string | null> {
  let problem = ''
  let handle = ''
  try {
    if (network === 'x') handle = await xName(await xToken(env))
    else {
      const response = await ask(`${MASTODON}/api/v1/accounts/verify_credentials`, { headers: { Authorization: `Bearer ${env.MASTODON_TOKEN}` } })
      if (!response.ok) throw new Refused(await reason(response))
      handle = ((await response.json()) as { username: string }).username
    }
    if (handle.toLowerCase() !== ACCOUNTS[network].handle.toLowerCase()) {
      problem = `This is @${handle}, not @${ACCOUNTS[network].handle}.`
      handle = ''
    }
  } catch (error) {
    problem = `${ACCOUNTS[network].label} didn’t let Vela in: ${error instanceof Refused ? error.message : 'it didn’t answer'}.`
  }
  await env.DB.prepare('UPDATE accounts SET handle = ?, problem = ? WHERE network = ?').bind(handle, problem, network).run()
  return problem || null
}

// MARK: Posting

/** The last step of a post. Only a clear no means nothing was posted. */
async function create(url: string, init: RequestInit): Promise<Record<string, any>> {
  let response: Response
  try {
    response = await ask(url, init)
  } catch {
    throw new Unsure('The network didn’t answer.')
  }
  if (response.status >= 400 && response.status < 500 && response.status !== 408) throw new Refused(await reason(response))
  if (!response.ok) throw new Unsure(`The network had an error (${response.status}).`)
  return ((await response.json().catch(() => ({}))) ?? {}) as Record<string, any>
}

async function upload(url: string, init: RequestInit): Promise<Record<string, any>> {
  const response = await ask(url, init)
  if (!response.ok) throw new Refused(`A picture wasn’t accepted: ${await reason(response)}`)
  return (await response.json().catch(() => ({}))) as Record<string, any>
}

/** Puts a post on a network. Throws Refused when nothing was posted, and Unsure when it may have been. */
export async function send(env: Env, network: string, text: string, pictures: Picture[], once: string): Promise<Sent> {
  const files: { picture: Picture; file: Blob }[] = []
  for (const picture of pictures) {
    const data = await env.PICTURES.get(picture.id, 'arrayBuffer')
    if (!data) throw new Refused('A picture is missing')
    files.push({ picture, file: new Blob([data], { type: picture.type }) })
  }
  return network === 'x' ? sendX(env, text, files, once) : sendMastodon(env, text, files, once)
}

async function sendX(env: Env, text: string, files: { picture: Picture; file: Blob }[], once: string): Promise<Sent> {
  const Authorization = `Bearer ${await xToken(env)}`
  const media: string[] = []
  for (const { picture, file } of files) {
    const form = new FormData()
    form.set('media', file, 'picture')
    form.set('media_category', 'tweet_image')
    const id = String((await upload(`${X}/media/upload`, { method: 'POST', headers: { Authorization }, body: form })).data?.id ?? '')
    if (!id) throw new Refused('X didn’t take a picture')
    await upload(`${X}/media/metadata`, {
      method: 'POST',
      headers: { Authorization, 'Content-Type': 'application/json' },
      body: JSON.stringify({ id, metadata: { alt_text: { text: picture.alt } } }),
    })
    media.push(id)
  }
  const body = await create(`${X}/tweets`, {
    method: 'POST',
    headers: { Authorization, 'Content-Type': 'application/json', 'Idempotency-Key': once },
    body: JSON.stringify({ text, ...(media.length ? { media: { media_ids: media } } : {}) }),
  })
  const id = String(body.data?.id ?? '')
  return { id, url: /^\d+$/.test(id) ? `${ACCOUNTS.x.page}/status/${id}` : ACCOUNTS.x.page }
}

async function sendMastodon(env: Env, text: string, files: { picture: Picture; file: Blob }[], once: string): Promise<Sent> {
  const Authorization = `Bearer ${env.MASTODON_TOKEN}`
  const media: string[] = []
  for (const { picture, file } of files) {
    const form = new FormData()
    form.set('file', file, 'picture')
    form.set('description', picture.alt)
    const id = String((await upload(`${MASTODON}/api/v2/media`, { method: 'POST', headers: { Authorization }, body: form })).id ?? '')
    if (!id) throw new Refused('Mastodon didn’t take a picture')
    // A picture still being worked on can't be posted yet.
    for (let tries = 0; ; tries++) {
      const ready = await ask(`${MASTODON}/api/v1/media/${id}`, { headers: { Authorization } })
      if (ready.status === 200) break
      if (ready.status !== 206 || tries >= 10) throw new Refused('Mastodon couldn’t get a picture ready')
      await wait(1000)
    }
    media.push(id)
  }
  const body = await create(`${MASTODON}/api/v1/statuses`, {
    method: 'POST',
    headers: { Authorization, 'Content-Type': 'application/json', 'Idempotency-Key': once },
    body: JSON.stringify({ status: text, media_ids: media, visibility: 'public', language: 'en' }),
  })
  const url = String(body.url ?? '')
  return { id: String(body.id ?? ''), url: url.startsWith(`${MASTODON}/`) ? url : ACCOUNTS.mastodon.page }
}
