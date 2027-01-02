// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import { cleanDestination, today } from './rules.ts'
import type { Env } from './types.ts'

/**
 * Asks each page the links in use lead to whether it's there, and keeps its
 * answer. It asks the page itself, never the short link, so nothing is counted.
 * Forty pages at most, the longest unchecked first: a free Worker may make
 * fifty requests at a time.
 */
export async function checkDestinations(env: Env, get: typeof fetch = (...all) => fetch(...all)): Promise<void> {
  const { results } = await env.DB.prepare(
    'SELECT destination, MIN(checked) AS checked FROM links WHERE enabled = 1 GROUP BY destination ORDER BY checked LIMIT 40',
  ).bind().all<{ destination: string }>()
  const answers = await Promise.all(
    results.map(async ({ destination }) => {
      if (!cleanDestination(destination)) return { destination, status: 0 }
      try {
        const response = await get(destination, { headers: { 'User-Agent': 'Mozilla/5.0 (compatible; VelaLinkBot/1.0)' }, signal: AbortSignal.timeout(15_000) })
        await response.body?.cancel()
        return { destination, status: response.status }
      } catch {
        return { destination, status: 0 }
      }
    }),
  )
  if (!answers.length) return
  await env.DB.batch(
    answers.map(({ destination, status }) =>
      env.DB.prepare('UPDATE links SET checked = ?, status = ? WHERE destination = ?').bind(today(), status, destination),
    ),
  )
}
