// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Talking to Mastodon. The account is checked by name, so a key for somebody's
// own account can't make Vela's posts go there. X charges for posting through
// its API, so the maintainer posts there by hand.

import type { Env } from './types.ts'

/** The accounts Vela posts to. `auto` is whether posts there can be sent from here. */
export const ACCOUNTS: Record<string, { label: string; handle: string; page: string; auto: boolean }> = {
  x: { label: 'X', handle: 'VelaIRCApp', page: 'https://x.com/VelaIRCApp', auto: false },
  mastodon: { label: 'Mastodon', handle: 'VelaIRC', page: 'https://mastodon.social/@VelaIRC', auto: true },
}
const MASTODON = 'https://mastodon.social'

export interface Picture { id: string; type: string; alt: string }
export interface Sent { id: string; url: string }

/** The network said no, or was never asked: nothing was posted. */
export class Refused extends Error {}
/** No clear answer after asking: it may have been posted, so never ask again. */
export class Unsure extends Error {}

interface Account { network: string; handle: string; problem: string }

export const account = (env: Env, network: string) =>
  env.DB.prepare('SELECT * FROM accounts WHERE network = ?').bind(network).first<Account>()

export const isSetUp = (env: Env, network: string): boolean =>
  ACCOUNTS[network]?.auto === true && Boolean(env.MASTODON_TOKEN)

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

/** Asks Mastodon who we are, and keeps the answer. Only a clear no disconnects it. */
export async function testAccount(env: Env): Promise<void> {
  const ours = ACCOUNTS.mastodon.handle
  const keep = (handle: string | null, problem: string) =>
    env.DB.prepare("UPDATE accounts SET handle = COALESCE(?, handle), problem = ? WHERE network = 'mastodon'").bind(handle, problem).run()
  let response: Response
  try {
    response = await ask(`${MASTODON}/api/v1/accounts/verify_credentials`, { headers: { Authorization: `Bearer ${env.MASTODON_TOKEN}` } })
  } catch {
    return void (await keep(null, 'Mastodon didn’t answer.'))
  }
  if (!response.ok) {
    const no = response.status === 401 || response.status === 403
    return void (await keep(no ? '' : null, `Mastodon didn’t let Vela in: ${await reason(response)}.`))
  }
  const handle = String(((await response.json().catch(() => ({}))) as { username?: string }).username ?? '')
  const right = handle.toLowerCase() === ours.toLowerCase()
  await keep(right ? handle : '', right ? '' : `This is @${handle}, not @${ours}.`)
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
  if (!ACCOUNTS[network]?.auto) throw new Refused('Posts there are made by hand')
  const files: { picture: Picture; file: Blob }[] = []
  for (const picture of pictures) {
    const data = await env.PICTURES.get(picture.id, 'arrayBuffer')
    if (!data) throw new Refused('A picture is missing')
    files.push({ picture, file: new Blob([data], { type: picture.type }) })
  }
  return sendMastodon(env, text, files, once)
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
