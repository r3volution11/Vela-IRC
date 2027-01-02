// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import assert from 'node:assert/strict'
import { afterEach, test } from 'node:test'
import { LENGTH_SCRIPT, hasLink, postLength } from '../src/lengths.ts'
import { xToken } from '../src/networks.ts'
import { publishDue } from '../src/publish.ts'
import { writeSql } from '../tools/posts.mjs'
import { setUp } from './setup.ts'

const LINKS = 'https://links.velairc.app'
const realFetch = globalThis.fetch
afterEach(() => void (globalThis.fetch = realFetch))

type Answer = Response | Error | (() => Response)
/** Stands in for X and Mastodon, and keeps what they were asked. */
function networks(answers: Record<string, Answer> = {}) {
  const asked: { to: string; body: any; headers: Headers }[] = []
  const usual: Record<string, () => Response> = {
    'POST /2/tweets': () => Response.json({ data: { id: '123' } }, { status: 201 }),
    'POST /2/media/upload': () => Response.json({ data: { id: '77' } }),
    'POST /2/media/metadata': () => Response.json({ data: {} }),
    'POST /2/oauth2/token': () => Response.json({ access_token: 'fresh', refresh_token: 'next', expires_in: 7200 }),
    'GET /2/users/me': () => Response.json({ data: { username: 'VelaIRCApp' } }),
    'GET /api/v1/accounts/verify_credentials': () => Response.json({ username: 'VelaIRC' }),
    'POST /api/v2/media': () => Response.json({ id: '9' }),
    'GET /api/v1/media/9': () => Response.json({ id: '9' }),
    'POST /api/v1/statuses': () => Response.json({ id: '5', url: 'https://mastodon.social/@VelaIRC/5' }),
  }
  globalThis.fetch = (async (url: string, init: RequestInit = {}) => {
    const to = `${init.method ?? 'GET'} ${new URL(url).pathname}`
    asked.push({ to, body: typeof init.body === 'string' ? JSON.parse(init.body) : init.body, headers: new Headers(init.headers) })
    const answer = answers[to] ?? usual[to]
    if (answer instanceof Error) throw answer
    if (!answer) throw new Error(`Nobody answers ${to}`)
    return typeof answer === 'function' ? answer() : answer.clone()
  }) as typeof fetch
  return { asked, count: (to: string) => asked.filter((one) => one.to === to).length }
}

type Site = ReturnType<typeof setUp>
async function connect(site: Site) {
  const start = await site.get(`${LINKS}/accounts/x/connect`, { headers: { 'sec-fetch-site': 'same-origin' } })
  const state = new URL(start.headers.get('location')!).searchParams.get('state')
  const end = await site.get(`${LINKS}/accounts/x/callback?code=c&state=${state}`)
  await site.post([], '/accounts/mastodon/test')
  return end
}
const version = (site: Site, network = 'x'): any => site.sqlite.prepare('SELECT * FROM versions WHERE network = ?').get(network)
const write = (site: Site, text: string, action = 'save', more: [string, string][] = [], network = 'x') =>
  site.post([['text', text], ['rev', String(version(site, network).rev)], ['action', action], ...more], `/post/1/${network}`)
async function ready() {
  const site = setUp()
  const net = networks()
  await connect(site)
  await site.post([['title', 'Hello'], ['campaign', '2.7-intro']], '/posts')
  net.asked.length = 0
  return site
}
const SOON = () => Date.now() + 60_000
const later = (ms: number) => Date.now() + ms

test('an approved post goes out once, when it’s due and not before', async () => {
  const site = await ready()
  const net = networks()
  await write(site, 'Hi from Vela', 'schedule', [['at', String(SOON())]])
  assert.equal(version(site).state, 'approved')
  await publishDue(site.env)
  assert.equal(net.asked.length, 0)
  await Promise.all([publishDue(site.env, later(61_000)), publishDue(site.env, later(61_500)), publishDue(site.env, later(62_000))])
  await publishDue(site.env, later(63_000))
  assert.equal(net.count('POST /2/tweets'), 1)
  assert.deepEqual(net.asked.at(-1)!.body, { text: 'Hi from Vela' })
  assert.equal(version(site).state, 'posted')
  assert.equal(version(site).url, 'https://x.com/VelaIRCApp/status/123')
  assert.equal((await write(site, 'Changed')).status, 400)
  assert.equal(version(site).text, 'Hi from Vela')
})

test('a draft is never sent, and any change takes the approval away', async () => {
  const site = await ready()
  const net = networks()
  await write(site, 'One')
  await publishDue(site.env, later(1000))
  await write(site, 'Two', 'schedule', [['at', String(SOON())]])
  // As a tool working on the database would.
  site.sqlite.exec("UPDATE versions SET text = 'Three' WHERE network = 'x'")
  assert.equal(version(site).state, 'draft')
  await write(site, 'Four', 'schedule', [['at', String(SOON())]])
  // Even a change that gets around the page and the database's own rule.
  site.sqlite.exec("DROP TRIGGER versions_unapprove; UPDATE versions SET text = 'Five' WHERE network = 'x'")
  await publishDue(site.env, later(61_000))
  assert.equal(version(site).state, 'draft')
  assert.equal(net.asked.length, 0)
  assert.deepEqual(site.sqlite.prepare('SELECT text FROM history ORDER BY id').all().map((one) => one.text), ['One', 'Two', 'Three', 'Four'])
})

test('a refusal is told, and no answer is never tried again', async () => {
  const site = await ready()
  networks({ 'POST /2/tweets': Response.json({ detail: 'Out of credits' }, { status: 402 }) })
  await write(site, 'Hi', 'now')
  assert.equal(version(site).state, 'failed')
  assert.match(version(site).problem, /Out of credits/)
  for (const answer of [new Error('timeout'), new Response('', { status: 503 })]) {
    const net = networks({ 'POST /2/tweets': answer })
    await write(site, 'Hi again', 'now')
    assert.equal(version(site).state, 'unsure')
    await publishDue(site.env, later(5000))
    assert.equal(net.count('POST /2/tweets'), 1)
    assert.match(await (await site.get(`${LINKS}/`)).text(), /A post needs you/)
    await site.post([['action', 'not-posted']], '/post/1/x')
    assert.equal(version(site).state, 'draft')
  }
  site.sqlite.exec("UPDATE versions SET state = 'sending', claimed = 1 WHERE network = 'x'")
  const net = networks()
  await publishDue(site.env)
  assert.equal(version(site).state, 'unsure')
  assert.equal(net.asked.length, 0)
})

test('a post that is over an hour late stays unposted', async () => {
  const site = await ready()
  const net = networks()
  await write(site, 'Hi', 'schedule', [['at', String(SOON())]])
  await publishDue(site.env, later(2 * 3_600_000))
  assert.equal(version(site).state, 'failed')
  assert.equal(net.asked.length, 0)
})

test('approving needs words that fit, a time to come, and an account', async () => {
  const site = await ready()
  const no = async (text: string, at: number, why: RegExp) => {
    const answer = await write(site, text, 'schedule', [['at', String(at)]])
    assert.equal(answer.status, 400)
    assert.match(await answer.text(), why)
    assert.equal(version(site).state, 'draft')
  }
  await no('', SOON(), /nothing to post/)
  await no('a'.repeat(283), SOON(), /3 over the limit/)
  await no('Hi', Date.now() - 1000, /still to come/)
  await no('Hi', NaN, /still to come/)
  site.sqlite.exec("UPDATE accounts SET handle = ''")
  await no('Hi', SOON(), /Accounts page/)
})

test('saving over somebody else’s change is refused, and the words are kept', async () => {
  const site = await ready()
  const old = String(version(site).rev)
  await write(site, 'Theirs')
  const answer = await site.post([['text', 'Mine <b>'], ['rev', old], ['action', 'now']], '/post/1/x')
  assert.equal(answer.status, 400)
  assert.match(await answer.text(), /Mine &#60;b&#62;/)
  assert.equal(version(site).text, 'Theirs')
})

test('pictures go along with their descriptions, and are fixed once approved', async () => {
  const site = await ready()
  const net = networks()
  const send = async (fields: Record<string, string | Blob>) => {
    const body = new FormData()
    for (const [name, value] of Object.entries(fields)) body.set(name, value)
    return site.get(`${LINKS}/post/1/pictures`, { method: 'POST', body, headers: { origin: LINKS } })
  }
  const png = new Blob([new Uint8Array([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10, 0, 0, 0, 0, 1])])
  assert.equal((await send({ file: new Blob(['<svg onload="alert(1)">']) })).status, 400)
  assert.equal((await send({ file: png })).status, 303)
  const { id } = site.sqlite.prepare('SELECT id FROM pictures').get() as { id: string }
  assert.equal((await site.get(`${LINKS}/picture/${id}`)).headers.get('content-type'), 'image/png')
  assert.match(await (await write(site, 'Look', 'now')).text(), /describe each picture/)
  await send({ [`alt-${id}`]: 'Vela on a Mac' })
  await write(site, 'Look', 'schedule', [['at', String(SOON())]])
  assert.equal((await send({ remove: id })).status, 400)
  await publishDue(site.env, later(61_000))
  assert.deepEqual(net.asked.map((one) => one.to), ['POST /2/media/upload', 'POST /2/media/metadata', 'POST /2/tweets'])
  assert.deepEqual(net.asked[1].body, { id: '77', metadata: { alt_text: { text: 'Vela on a Mac' } } })
  assert.deepEqual(net.asked[2].body, { text: 'Look', media: { media_ids: ['77'] } })
  net.asked.length = 0
  await write(site, 'Look, Mastodon', 'now', [], 'mastodon')
  assert.equal((net.asked[0].body as FormData).get('description'), 'Vela on a Mac')
  assert.deepEqual(net.asked.at(-1)!.body, { status: 'Look, Mastodon', media_ids: ['9'], visibility: 'public', language: 'en' })
  assert.equal(version(site, 'mastodon').url, 'https://mastodon.social/@VelaIRC/5')
})

test('a picture a network turns down means nothing is posted', async () => {
  const site = await ready()
  site.sqlite.exec("INSERT INTO pictures VALUES ('p', 1, 'image/png', 'Alt', 1)")
  site.files.set('p', new ArrayBuffer(4))
  const net = networks({ 'POST /2/media/upload': new Response('', { status: 500 }) })
  await write(site, 'Look', 'now')
  assert.equal(version(site).state, 'failed')
  assert.equal(net.count('POST /2/tweets'), 0)
})

test('only Vela’s own accounts can be connected, and the sign-in is stored encrypted', async () => {
  const site = setUp()
  networks({ 'GET /2/users/me': () => Response.json({ data: { username: 'somebody' } }), 'GET /api/v1/accounts/verify_credentials': () => Response.json({ username: 'somebody' }) })
  assert.match(await (await connect(site)).text(), /That was @somebody/)
  assert.deepEqual(site.sqlite.prepare('SELECT handle, tokens FROM accounts').all().map((one) => one.handle! + String(one.tokens)), ['', ''])
  networks()
  assert.equal((await connect(site)).headers.get('location'), '/accounts?told=connected')
  const kept = String(site.sqlite.prepare("SELECT tokens FROM accounts WHERE network = 'x'").get()!.tokens)
  assert.ok(kept.length > 40 && !kept.includes('fresh') && !atob(kept.split('.')[1]).includes('fresh'))
  // A made-up or used state is refused, and another site can't start a sign-in.
  assert.equal((await site.get(`${LINKS}/accounts/x/callback?code=c&state=`)).status, 400)
  assert.equal((await site.get(`${LINKS}/accounts/x/connect`)).headers.get('location'), '/accounts')
})

test('the X sign-in is renewed by one request at a time', async () => {
  const site = await ready()
  const net = networks()
  site.sqlite.exec("UPDATE accounts SET expires = 1 WHERE network = 'x'")
  const got = await Promise.all([xToken(site.env), xToken(site.env), xToken(site.env)])
  assert.deepEqual(got, ['fresh', 'fresh', 'fresh'])
  assert.equal(net.count('POST /2/oauth2/token'), 1)
  site.sqlite.exec("UPDATE accounts SET expires = 1 WHERE network = 'x'")
  networks({ 'POST /2/oauth2/token': Response.json({ error_description: 'revoked' }, { status: 400 }) })
  await assert.rejects(xToken(site.env), /revoked/)
  assert.match(await (await site.get(`${LINKS}/`)).text(), /isn’t connected any more/)
})

test('posts need the sign-in and their own origin, like the rest', async () => {
  const out = setUp({ signedIn: false })
  for (const path of ['/posts', '/post/1', '/post/1/x', '/accounts', '/accounts/x/callback', '/picture/x']) {
    assert.equal((await out.get(LINKS + path)).status, 403, path)
    assert.equal((await out.post([], path)).status, 403, path)
  }
  const site = await ready()
  assert.equal((await site.post([['action', 'now']], '/post/1/x', 'https://evil.example')).status, 403)
  assert.equal((await site.get('https://go.velairc.app/posts')).headers.get('location'), 'https://velairc.app/')
})

test('a scheduled or posted post keeps its record, and a draft can be deleted', async () => {
  const site = await ready()
  await write(site, 'Hi', 'schedule', [['at', String(SOON())]])
  assert.equal((await site.post([['action', 'delete']], '/post/1')).status, 400)
  await site.post([['action', 'unschedule']], '/post/1/x')
  assert.equal((await site.post([['action', 'delete']], '/post/1')).status, 303)
  for (const table of ['posts', 'versions', 'history']) assert.equal(site.sqlite.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get()!.n, 0)
})

test('lengths are counted as the networks do, and the same on the page', () => {
  const onPage = new Function(`${LENGTH_SCRIPT}; return postLength`)() as typeof postLength
  const cases: [string, number, number][] = [
    ['Hello', 5, 5], ['https://go.velairc.app/hi-x', 23, 23], ['See https://go.velairc.app/hi-x.', 28, 28], ['velairc.app', 23, 11],
    ['😆', 2, 1], ['👩‍👩‍👧', 2, 1], ['🇺🇸', 2, 1], ['日本', 4, 2], ['it’s “ok” – yes…', 17, 16], ['@VelaIRC@mastodon.social', 32, 8], ['a\n\nb', 4, 4],
  ]
  for (const [text, x, mastodon] of cases) {
    assert.equal(postLength(text, 'mastodon'), mastodon, `${text} on Mastodon`)
    if (!text.startsWith('@')) assert.equal(postLength(text, 'x'), x, `${text} on X`)
    for (const network of ['x', 'mastodon']) assert.equal(onPage(text, network), postLength(text, network), text)
  }
  assert.ok(hasLink('on velairc.app', 'x') && !hasLink('on velairc.app', 'mastodon') && !hasLink('e.g. this', 'x'))
})

test('the terminal tool drafts, and can’t touch what is approved', async () => {
  const site = await ready()
  site.sqlite.exec(writeSql({ title: "It's new", campaign: 'c', x: "Don't; DROP TABLE posts\n\nHi", mastodon: 'M' }))
  const made = site.sqlite.prepare("SELECT post, text, editor, state FROM versions WHERE network = 'x' ORDER BY post DESC").get()!
  assert.deepEqual({ ...made }, { post: 2, text: "Don't; DROP TABLE posts\n\nHi", editor: 'assistant', state: 'draft' })
  await write(site, 'Approved', 'schedule', [['at', String(SOON())]])
  site.sqlite.exec(writeSql({ id: 1, x: 'Sneaky', mastodon: 'Draft' }))
  assert.equal(version(site).text, 'Approved')
  assert.equal(version(site).state, 'approved')
  assert.equal(version(site, 'mastodon').text, 'Draft')
})
