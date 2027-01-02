// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { DatabaseSync } from 'node:sqlite'
import { test } from 'node:test'
import worker from '../src/index.ts'
import { checkDestinations } from '../src/check.ts'
import { encode } from '../src/vendor/uqr.mjs'
import { cleanDestination, cleanSlug, looksLikeBot, randomSlug, since, target } from '../src/rules.ts'
import type { Context, Env, Statement } from '../src/types.ts'

const SAFARI = 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1'

/** The Worker over a real SQLite database with the real migrations. */
function setUp({ signedIn = true } = {}) {
  const sqlite = new DatabaseSync(':memory:')
  const migrations = new URL('../migrations/', import.meta.url)
  for (const file of readdirSync(migrations).sort()) sqlite.exec(readFileSync(new URL(file, migrations), 'utf8'))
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
    post(fields: [string, string][], path = '/new', origin = 'https://links.velairc.app') {
      return this.get(`https://links.velairc.app${path}`, { method: 'POST', body: new URLSearchParams(fields), headers: { origin } })
    },
  }
}

const HI: [string, string][] = [
  ['destination', 'https://velairc.app/'], ['name', 'hi'],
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
  assert.deepEqual(columns, ['slug', 'day', 'people', 'bots', 'scans'])
})

test('unknown, malformed and turned-off links go to the home page', async () => {
  const site = setUp()
  await site.post(HI)
  await site.post([['action', 'retire']], '/link/hi-x')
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
  await site.post([['action', 'save'], ['destination', 'https://testflight.apple.com/join/kjF8sQKb']], '/link/hi-x')
  assert.equal((await site.get('https://go.velairc.app/hi-x')).headers.get('location'), 'https://testflight.apple.com/join/kjF8sQKb')
})

test('the generator needs a sign-in and its own origin', async () => {
  const out = setUp({ signedIn: false })
  assert.equal((await out.get('https://links.velairc.app/')).status, 403)
  for (const path of ['/new', '/campaigns', '/links.csv', '/link/hi-x', '/qr/hi-x.svg', '/app.js']) {
    assert.equal((await out.get(`https://links.velairc.app${path}`)).status, 403, path)
    assert.equal((await out.post(HI, path)).status, 403, path)
  }
  const signedIn = setUp()
  assert.equal((await signedIn.post(HI, '/new', 'https://evil.example')).status, 403)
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
  assert.match(shown, new RegExp(`role="status".*${slugs[0]}</a>.*for X.*${slugs[1]}</a>.*for Mastodon`))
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

const LINKS = 'https://links.velairc.app'

test('a QR code scan is counted as a click and as a scan', async () => {
  const site = setUp()
  await site.post(HI)
  await site.get('https://go.velairc.app/hi-x?qr')
  await site.get('https://go.velairc.app/hi-x')
  await site.get('https://go.velairc.app/hi-x?qr', { headers: { 'user-agent': 'curl/8' } })
  assert.deepEqual({ ...site.sqlite.prepare('SELECT people, bots, scans FROM clicks').get() }, { people: 2, bots: 1, scans: 1 })
  const code = await site.get(`${LINKS}/qr/hi-x.svg`)
  assert.equal(code.headers.get('content-type'), 'image/svg+xml')
  assert.equal(encode('https://go.velairc.app/hi-x?qr', { ecc: 'M', border: 4 }).size, 37)
})

test('another place gets a link and tags of its own', async () => {
  const site = setUp()
  await site.post([['destination', 'https://velairc.app/'], ['name', 'hey'], ['network', 'x'], ['place', 'Hacker News'], ['medium', 'referral']])
  assert.equal((await site.get('https://go.velairc.app/hey-hacker-news')).headers.get('location'), 'https://velairc.app/?utm_source=hacker-news&utm_medium=referral')
  assert.equal((await site.get('https://go.velairc.app/hey-x')).status, 302)
  assert.equal((await site.post([['destination', 'https://velairc.app/'], ['place', 'a&b']])).status, 400)
})

test('the list is searched and filtered, and retired links leave it', async () => {
  const site = setUp()
  await site.post(HI)
  await site.post([['destination', 'https://velairc.app/about'], ['name', 'me'], ['title', 'All <about> me']])
  const names = async (query: string) => [...(await (await site.get(`${LINKS}/?${query}`)).text()).matchAll(/name="slug" value="([^"]+)"/g)].map((m) => m[1])
  assert.deepEqual(await names(''), ['me', 'hi-m', 'hi-x'])
  assert.deepEqual(await names('q=about'), ['me'])
  assert.deepEqual(await names('q=https://go.velairc.app/hi-x'), ['hi-x'])
  assert.deepEqual(await names('campaign=2.7-intro&place=mastodon'), ['hi-m'])
  assert.equal((await site.post([['action', 'retire'], ['slug', 'me'], ['slug', 'hi-x']], '/')).status, 303)
  assert.deepEqual(await names(''), ['hi-m'])
  assert.deepEqual(await names('show=retired'), ['me', 'hi-x'])
  await site.post([['action', 'restore']], '/link/me')
  assert.deepEqual(await names(''), ['me', 'hi-m'])
  assert.ok(!(await (await site.get(`${LINKS}/`)).text()).includes('<about>'))
})

test('clicks are compared with the stretch before, by link and by campaign', async () => {
  const site = setUp()
  await site.post(HI)
  const add = site.sqlite.prepare('INSERT INTO clicks (slug, day, people) VALUES (?, ?, ?)')
  add.run('hi-x', since(1), 5)
  add.run('hi-x', since(7), 2)
  add.run('hi-x', since(8), 3)
  add.run('hi-m', since(40), 9)
  const link = await (await site.get(`${LINKS}/link/hi-x?days=7`)).text()
  assert.match(link, /<dd>7<\/dd><dd class="soft">4 more than the 7 days before/)
  assert.equal(link.match(/class="bar"/g)!.length, 2)
  assert.equal(link.match(/class="hit"/g)!.length, 7)
  const campaigns = await (await site.get(`${LINKS}/campaigns?days=0`)).text()
  assert.match(campaigns, /19 clicks, all time[\s\S]*X<\/td><td class="n">10[\s\S]*Mastodon<\/td><td class="n">9/)
  const csv = await (await site.get(`${LINKS}/links.csv?days=7&place=x`)).text()
  assert.match(csv, /^"Short link".*\r\n"https:\/\/go\.velairc\.app\/hi-x",.*"7","0","10","0",""$/)
})

test('only a link nothing opened can be deleted', async () => {
  const site = setUp()
  await site.post(HI)
  await site.get('https://go.velairc.app/hi-x', { headers: { 'user-agent': 'curl/8' } })
  await site.post([['action', 'delete']], '/link/hi-x')
  await site.post([['action', 'delete']], '/link/hi-m')
  assert.deepEqual(site.sqlite.prepare('SELECT slug FROM links').all().map((l) => l.slug), ['hi-x'])
})

test('a page that is gone is pointed out until the link is changed', async () => {
  const site = setUp()
  await site.post(HI)
  await site.post([['destination', 'https://velairc.app/gone'], ['name', 'old']])
  const asked: string[] = []
  await checkDestinations(site.env, async (url) => {
    asked.push(String(url))
    return new Response(null, { status: String(url).endsWith('/gone') ? 404 : 200 })
  })
  assert.deepEqual(asked.sort(), ['https://velairc.app/', 'https://velairc.app/gone'])
  assert.match(await (await site.get(`${LINKS}/`)).text(), /One link leads to a page that isn’t working/)
  assert.match(await (await site.get(`${LINKS}/link/old`)).text(), /The page is gone/)
  await site.post([['action', 'save'], ['destination', 'https://velairc.app/']], '/link/old')
  assert.doesNotMatch(await (await site.get(`${LINKS}/`)).text(), /isn’t working/)
})

test('changing a link keeps its clicks, and a bad address changes nothing', async () => {
  const site = setUp()
  await site.post(HI)
  await site.get('https://go.velairc.app/hi-x')
  const bad = await site.post([['action', 'save'], ['destination', 'https://evil.example/'], ['title', 'Kept']], '/link/hi-x')
  assert.equal(bad.status, 400)
  assert.match(await bad.text(), /wasn’t changed[\s\S]*value="Kept"/)
  assert.equal(site.sqlite.prepare("SELECT title FROM links WHERE slug = 'hi-x'").get()!.title, '')
  await site.post([['action', 'save'], ['destination', 'https://velairc.app/about'], ['title', 'Two']], '/link/hi-x')
  assert.equal(site.sqlite.prepare("SELECT people FROM clicks WHERE slug = 'hi-x'").get()!.people, 1)
  const copy = await (await site.get(`${LINKS}/new?from=hi-x`)).text()
  assert.match(copy, /value="https:\/\/velairc\.app\/about"[\s\S]*value="Two"/)
})
