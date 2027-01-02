// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import { readFileSync, readdirSync } from 'node:fs'
import { DatabaseSync } from 'node:sqlite'
import worker from '../src/index.ts'
import type { Context, Env, Statement } from '../src/types.ts'

export const SAFARI = 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1'

/** The Worker over a real SQLite database with the real migrations. */
export function setUp({ signedIn = true } = {}) {
  const sqlite = new DatabaseSync(':memory:')
  const migrations = new URL('../migrations/', import.meta.url)
  for (const file of readdirSync(migrations).sort()) sqlite.exec(readFileSync(new URL(file, migrations), 'utf8'))
  const prepare = (sql: string, values: any[] = []): Statement => ({
    bind: (...next: unknown[]) => prepare(sql, next),
    first: async <T>() => (sqlite.prepare(sql).get(...values) as T) ?? null,
    all: async <T>() => ({ results: sqlite.prepare(sql).all(...values) as T[] }),
    run: async () => sqlite.prepare(sql).run(...values),
  })
  const files = new Map<string, ArrayBuffer>()
  const env: Env = {
    X_CLIENT_ID: 'id', X_CLIENT_SECRET: 'secret', MASTODON_TOKEN: 'token',
    PICTURES: { get: async (key) => files.get(key) ?? null, put: async (key, value) => void files.set(key, value), delete: async (key) => void files.delete(key) },
    DB: { prepare, batch: (all) => Promise.all(all.map((one) => one.run())) },
  }
  const work: Promise<unknown>[] = []
  const ctx: Context = { waitUntil: (p) => void work.push(p), ...(signedIn ? { access: { aud: 'test' } } : {}) }
  return {
    sqlite, env, files,
    async get(url: string, init: RequestInit = {}) {
      const response = await worker.fetch(new Request(url, { headers: { 'user-agent': SAFARI }, ...init }), env, ctx)
      await Promise.all(work.splice(0))
      return response
    },
    post(fields: [string, string][], path = '/new', origin = 'https://links.velairc.app') {
      return this.get(`https://links.velairc.app${path}`, { method: 'POST', body: new URLSearchParams(fields), headers: { origin } })
    },
  }
}
