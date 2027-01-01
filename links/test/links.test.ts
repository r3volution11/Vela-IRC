// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { DatabaseSync } from 'node:sqlite'
import { test } from 'node:test'
import worker from '../src/index.ts'
import { cleanDestination, cleanSlug, looksLikeBot, randomSlug, target } from '../src/rules.ts'
import type { Context, Env, Statement } from '../src/types.ts'

const SAFARI = 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1'

/** The Worker over a real SQLite database with the real migration. */
function setUp({ signedIn = true } = {}) {
  const sqlite = new DatabaseSync(':memory:')
  sqlite.exec(readFileSync(new URL('../migrations/0001_links.sql', import.meta.url), 'utf8'))
  const prepare = (sql: string, values: any[] = []): Statement => ({
    bind: (...next: unknown[]) => prepare(sql, next),
    first: async <T>() => (sqlite.prepare(sql).get(...values) as T) ?? null,
    all: async <T>() => ({ results: sqlite.prepare(sql).all(...values) as T[] }),
    run: async () => sqlite.prepare(sql).run(...values),
  })
  const env: Env = { DB: { prepare, batch: (all) => Promise.all(all.map((one) => one.run())) } }
  const work: Promise<unknown>[] = []
  const ctx: Context = { waitUntil: (p) => void work.push(p), ...(signedIn ? { access: { aud: 'test' } } : {}) }
  return {
    sqlite, env,
    async get(url: string, init: RequestInit = {}) {
      const response = await worker.fetch(new Request(url, { headers: { 'user-agent': SAFARI }, ...init }), env, ctx)
      await Promise.all(work.splice(0))
      return response
    },
    post(fields: [string, string][], origin = 'https://links.velairc.app') {
      return this.get('https://links.velairc.app/', { method: 'POST', body: new URLSearchParams(fields), headers: { origin } })
    },
  }
}

const HI: [string, string][] = [
  ['action', 'create'], ['destination', 'https://velairc.app/'], ['name', 'hi'],
  ['network', 'x'], ['network', 'mastodon'], ['campaign', '2.7 Intro'],
]

test('one form makes a link for each network, and each is counted apart', async () => {
  const site = setUp()
  assert.equal((await site.post(HI)).status, 303)
  const x = await site.get('https://go.velairc.app/hi-x')
  assert.equal(x.status, 302)
  assert.equal(x.headers.get('location'), 'https://velairc.app/?utm_source=x&utm_medium=social&utm_campaign=2.7-intro')
  assert.equal(x.headers.get('cache-control'), 'no-store')
  assert.equal(x.headers.get('set-cookie'), null)
  await site.get('https://go.velairc.app/HI-X/')
  await site.get('https://go.velairc.app/hi-m')
  await site.get('https://go.velairc.app/hi-m', { headers: { 'user-agent': 'Mastodon/4.6.0 (http.rb/5.3.1; +https://mastodon.social/) Bot' } })
  await site.get('https://go.velairc.app/hi-m', { method: 'HEAD' })
  const clicks = site.sqlite.prepare('SELECT slug, people, bots FROM clicks ORDER BY slug').all().map((c) => ({ ...c }))
  assert.deepEqual(clicks, [{ slug: 'hi-m', people: 1, bots: 1 }, { slug: 'hi-x', people: 2, bots: 0 }])
})

test('a click stores a total and nothing else', () => {
  const columns = setUp().sqlite.prepare("SELECT name FROM pragma_table_info('clicks') ORDER BY cid").all().map((c) => c.name)
  assert.deepEqual(columns, ['slug', 'day', 'people', 'bots'])
})

test('unknown, malformed and turned-off links go to the home page', async () => {
  const site = setUp()
  await site.post(HI)
  await site.post([['action', 'change'], ['slug', 'hi-x'], ['destination', 'https://velairc.app/']])
  for (const path of ['', 'nope', 'favicon.ico', '%00', 'hi-x', '//evil.example']) {
    assert.equal((await site.get(`https://go.velairc.app/${path}`)).headers.get('location'), 'https://velairc.app/', path)
  }
})

test('a database that is away still sends people to Vela', async () => {
  const site = setUp()
  site.sqlite.close()
  assert.equal((await site.get('https://go.velairc.app/hi-x')).headers.get('location'), 'https://velairc.app/')
})

test('a link can be pointed somewhere else later', async () => {
  const site = setUp()
  await site.post(HI)
  await site.post([['action', 'change'], ['slug', 'hi-x'], ['enabled', 'on'], ['destination', 'https://testflight.apple.com/join/kjF8sQKb']])
  assert.equal((await site.get('https://go.velairc.app/hi-x')).headers.get('location'), 'https://testflight.apple.com/join/kjF8sQKb')
})

test('the generator needs a sign-in and its own origin', async () => {
  const out = setUp({ signedIn: false })
  assert.equal((await out.get('https://links.velairc.app/')).status, 403)
  assert.equal((await out.post(HI)).status, 403)
  const signedIn = setUp()
  assert.equal((await signedIn.post(HI, 'https://evil.example')).status, 403)
  assert.equal(signedIn.sqlite.prepare('SELECT COUNT(*) AS n FROM links').get()!.n, 0)
  // The public address never shows it, signed in or not.
  assert.equal((await signedIn.get('https://go.velairc.app/')).status, 302)
})

test('a taken name is refused whole, and what was typed is kept and escaped', async () => {
  const site = setUp()
  await site.post([['destination', 'https://velairc.app/about'], ['name', 'hi-m']])
  const again = await site.post(HI)
  assert.equal(again.status, 400)
  assert.equal(site.sqlite.prepare('SELECT COUNT(*) AS n FROM links').get()!.n, 1)
  const bad = await (await site.post([['destination', '"><script>alert(1)</script>'], ['name', 'a']])).text()
  assert.ok(!bad.includes('<script>'))
})

test('random links are three letters, different for each network, and never repeat', async () => {
  const site = setUp()
  const made = await site.post([...HI, ['random', '1']])
  const slugs = new URL(made.headers.get('location')!, 'https://links.velairc.app').searchParams.getAll('made')
  assert.equal(slugs.length, 2)
  for (const slug of slugs) assert.match(slug, /^[a-z]{3}$/)
  assert.match((await site.get(`https://go.velairc.app/${slugs[0]}`)).headers.get('location')!, /utm_source=x&/)
  assert.match((await site.get(`https://go.velairc.app/${slugs[1]}`)).headers.get('location')!, /utm_source=mastodon&/)
  const shown = await (await site.get(`https://links.velairc.app${made.headers.get('location')}&made=nonsense`)).text()
  assert.match(shown, new RegExp(`role="status".*${slugs[0]}</code> for X.*${slugs[1]}</code> for Mastodon`))
  assert.ok(!shown.includes('nonsense'))
  // Enough of them that, without the check for taken ones, some would repeat.
  for (let i = 0; i < 600; i++) assert.equal((await site.post([['destination', 'https://velairc.app/']])).status, 303)
  assert.equal(site.sqlite.prepare('SELECT COUNT(*) AS n FROM links').get()!.n, 602)
})

test('links lead only to Vela', () => {
  for (const good of ['https://velairc.app/about#x', 'https://apps.apple.com/us/app/vela-irc/id6844703471?pt=1&ct=x&mt=8', 'https://testflight.apple.com/join/kjF8sQKb', 'https://github.com/r3volution11/Vela-IRC/releases']) {
    assert.ok(cleanDestination(good), good)
  }
  for (const bad of ['http://velairc.app/', 'https://velairc.app.evil.example/', 'https://velairc.app@evil.example/', 'https://apps.apple.com/app/id1', 'https://github.com/r3volution11/Vela-IRC-evil', 'javascript:alert(1)', '']) {
    assert.equal(cleanDestination(bad), null, bad)
  }
})

test('campaign tags go only to velairc.app, and keep the rest of the address', () => {
  const tags = { source: 'x', campaign: 'c' }
  assert.equal(target({ destination: 'https://velairc.app/help/privacy?device=mac#this-website', ...tags }), 'https://velairc.app/help/privacy?device=mac&utm_source=x&utm_medium=social&utm_campaign=c#this-website')
  assert.equal(target({ destination: 'https://testflight.apple.com/join/kjF8sQKb', ...tags }), 'https://testflight.apple.com/join/kjF8sQKb')
})

test('names and bots', () => {
  assert.equal(cleanSlug('/27-X.'), '27-x')
  for (const bad of ['', '-a', 'a b', 'a/b', 'a'.repeat(41)]) assert.equal(cleanSlug(bad), null, bad)
  for (let i = 0; i < 2000; i++) assert.match(randomSlug(), /^(?!fgt|kkk|kys)[b-df-hjkmnp-tv-z]{3}$/)
  const bot = (agent: string, more = {}) => looksLikeBot(new Headers({ 'user-agent': agent, ...more }))
  assert.equal(bot(SAFARI), false)
  assert.equal(bot(SAFARI, { 'sec-purpose': 'prefetch;prerender' }), true)
  for (const agent of ['', 'curl/8.0', 'Twitterbot/1.0', 'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)']) assert.equal(bot(agent), true, agent)
})
