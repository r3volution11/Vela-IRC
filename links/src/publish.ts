// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Sending approved posts when they're due. A post is claimed before it's sent,
// and only a claimed one is, so it can't go out twice. When a network doesn't
// say what happened, the maintainer looks: it's never sent again on a guess.

import { Refused, Unsure, account, send } from './networks.ts'
import type { Picture } from './networks.ts'
import type { Env } from './types.ts'

export interface Version {
  post: number
  network: string
  text: string
  rev: number
  editor: string
  edited: number
  state: 'draft' | 'approved' | 'sending' | 'posted' | 'failed' | 'unsure'
  approved: string
  due: number
  claimed: number
  posted: number
  remote: string
  url: string
  problem: string
}

const HOUR = 3_600_000

export const picturesOf = async (env: Env, post: number): Promise<Picture[]> =>
  (await env.DB.prepare('SELECT id, type, alt FROM pictures WHERE post = ? ORDER BY added, id').bind(post).all<Picture>()).results

/** What an approval covers, to the letter. */
export const fingerprint = (text: string, pictures: Picture[]): string =>
  JSON.stringify([text, pictures.map(({ id, alt }) => [id, alt])])

export async function publishDue(env: Env, now = Date.now()): Promise<void> {
  // The Worker stopped halfway, so nobody knows whether these went out.
  await env.DB.prepare("UPDATE versions SET state = 'unsure', problem = 'Posting stopped partway.' WHERE state = 'sending' AND claimed < ?").bind(now - HOUR / 6).run()
  const { results } = await env.DB.prepare("SELECT post, network FROM versions WHERE state = 'approved' AND due <= ? ORDER BY due LIMIT 4").bind(now).all<Version>()
  for (const { post, network } of results) await publish(env, post, network, now)
}

export async function publish(env: Env, post: number, network: string, now = Date.now()): Promise<void> {
  const one = await env.DB.prepare(
    "UPDATE versions SET state = 'sending', claimed = ?, problem = '' WHERE post = ? AND network = ? AND state = 'approved' AND due <= ? RETURNING *",
  ).bind(now, post, network, now).first<Version>()
  if (!one) return
  const end = (state: Version['state'], problem = '', id = '', url = '') =>
    env.DB.prepare("UPDATE versions SET state = ?, problem = ?, remote = ?, url = ?, posted = ?, approved = '' WHERE post = ? AND network = ? AND state = 'sending' AND claimed = ?")
      .bind(state, problem, id, url, state === 'posted' ? Date.now() : 0, post, network, now).run()

  if (now - one.due > HOUR) return void (await end('failed', 'Its time passed more than an hour ago, so it wasn’t posted late.'))
  const pictures = await picturesOf(env, post)
  if (one.approved !== fingerprint(one.text, pictures)) return void (await end('draft', 'It changed after you approved it, so it wasn’t posted.'))
  if (!(await account(env, network))?.handle) return void (await end('failed', 'The account isn’t connected. Nothing was posted.'))
  let sent
  try {
    sent = await send(env, network, one.text, pictures, `vela-${post}-${network}-${one.rev}-${one.due}`)
  } catch (error) {
    if (error instanceof Unsure) return void (await end('unsure', error.message))
    return void (await end('failed', error instanceof Refused ? `${error.message}. Nothing was posted.` : 'The network didn’t answer. Nothing was posted.'))
  }
  await end('posted', '', sent.id, sent.url)
}
