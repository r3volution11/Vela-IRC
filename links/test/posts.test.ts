// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import assert from 'node:assert/strict'
import { afterEach, test } from 'node:test'
import { LENGTH_SCRIPT, postLength } from '../src/lengths.ts'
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
const connect = (site: Site) => site.post([], '/accounts/mastodon/test')
const version = (site: Site, network = 'mastodon'): any => site.sqlite.prepare('SELECT * FROM versions WHERE network = ?').get(network)
const write = (site: Site, text: string, action = 'save', more: [string, string][] = [], network = 'mastodon') =>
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
  assert.equal(net.count('POST /api/v1/statuses'), 1)
  assert.deepEqual(net.asked.at(-1)!.body, { status: 'Hi from Vela', media_ids: [], visibility: 'public', language: 'en' })
  assert.equal(version(site).state, 'posted')
  assert.equal(version(site).url, 'https://mastodon.social/@VelaIRC/5')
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
  site.sqlite.exec("UPDATE versions SET text = 'Three' WHERE network = 'mastodon'")
  assert.equal(version(site).state, 'draft')
  await write(site, 'Four', 'schedule', [['at', String(SOON())]])
  // Even a change that gets around the page and the database's own rule.
  site.sqlite.exec("DROP TRIGGER versions_unapprove; UPDATE versions SET text = 'Five' WHERE network = 'mastodon'")
  await publishDue(site.env, later(61_000))
  assert.equal(version(site).state, 'draft')
  assert.equal(net.asked.length, 0)
  assert.deepEqual(site.sqlite.prepare('SELECT text FROM history ORDER BY id').all().map((one) => one.text), ['One', 'Two', 'Three', 'Four'])
})

test('a refusal is told, and no answer is never tried again', async () => {
  const site = await ready()
  networks({ 'POST /api/v1/statuses': Response.json({ detail: 'Out of credits' }, { status: 402 }) })
  await write(site, 'Hi', 'now')
  assert.equal(version(site).state, 'failed')
  assert.match(version(site).problem, /Out of credits/)
  for (const answer of [new Error('timeout'), new Response('', { status: 503 })]) {
    const net = networks({ 'POST /api/v1/statuses': answer })
    await write(site, 'Hi again', 'now')
    assert.equal(version(site).state, 'unsure')
    await publishDue(site.env, later(5000))
    assert.equal(net.count('POST /api/v1/statuses'), 1)
    assert.match(await (await site.get(`${LINKS}/`)).text(), /A post needs you/)
    await site.post([['action', 'not-posted']], '/post/1/mastodon')
    assert.equal(version(site).state, 'draft')
  }
  site.sqlite.exec("UPDATE versions SET state = 'sending', claimed = 1 WHERE network = 'mastodon'")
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
  await no('a'.repeat(503), SOON(), /3 over the limit/)
  await no('Hi', Date.now() - 1000, /still to come/)
  await no('Hi', NaN, /still to come/)
  site.sqlite.exec("UPDATE accounts SET handle = ''")
  await no('Hi', SOON(), /Accounts page/)
})

test('saving over somebody else’s change is refused, and the words are kept', async () => {
  const site = await ready()
  const old = String(version(site).rev)
  await write(site, 'Theirs')
  const answer = await site.post([['text', 'Mine <b>'], ['rev', old], ['action', 'now']], '/post/1/mastodon')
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
  assert.deepEqual(net.asked.map((one) => one.to), ['POST /api/v2/media', 'GET /api/v1/media/9', 'POST /api/v1/statuses'])
  assert.equal((net.asked[0].body as FormData).get('description'), 'Vela on a Mac')
  assert.deepEqual(net.asked[2].body, { status: 'Look', media_ids: ['9'], visibility: 'public', language: 'en' })
})

test('a picture a network turns down means nothing is posted', async () => {
  const site = await ready()
  site.sqlite.exec("INSERT INTO pictures VALUES ('p', 1, 'image/png', 'Alt', 1)")
  site.files.set('p', new ArrayBuffer(4))
  const net = networks({ 'POST /api/v2/media': new Response('', { status: 500 }) })
  await write(site, 'Look', 'now')
  assert.equal(version(site).state, 'failed')
  assert.equal(net.count('POST /api/v1/statuses'), 0)
})

test('posts need the sign-in and their own origin, like the rest', async () => {
  const out = setUp({ signedIn: false })
  for (const path of ['/posts', '/post/1', '/post/1/x', '/accounts', '/picture/x']) {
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
  await site.post([['action', 'unschedule']], '/post/1/mastodon')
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
})

test('the terminal tool drafts, and can’t touch what is approved', async () => {
  const site = await ready()
  site.sqlite.exec(writeSql({ title: "It's new", campaign: 'c', x: "Don't; DROP TABLE posts\n\nHi", mastodon: 'M' }))
  const made = site.sqlite.prepare("SELECT post, text, editor, state FROM versions WHERE network = 'x' ORDER BY post DESC").get()!
  assert.deepEqual({ ...made }, { post: 2, text: "Don't; DROP TABLE posts\n\nHi", editor: 'assistant', state: 'draft' })
  await write(site, 'Approved', 'schedule', [['at', String(SOON())]])
  site.sqlite.exec(writeSql({ id: 1, x: 'Draft', mastodon: 'Sneaky' }))
  assert.equal(version(site).text, 'Approved')
  assert.equal(version(site).state, 'approved')
  assert.equal(version(site, 'x').text, 'Draft')
})

test('only Vela’s own account can be connected, and a hiccup doesn’t disconnect it', async () => {
  const site = setUp()
  const known = () => site.sqlite.prepare('SELECT handle, problem FROM accounts').get() as { handle: string; problem: string }
  const who = 'GET /api/v1/accounts/verify_credentials'
  networks({ [who]: Response.json({ username: 'somebody' }) })
  await connect(site)
  assert.equal(known().handle, '')
  assert.match(known().problem, /This is @somebody/)
  networks()
  await connect(site)
  assert.deepEqual({ ...known() }, { handle: 'VelaIRC', problem: '' })
  for (const hiccup of [new Error('timeout'), new Response('', { status: 502 })]) {
    networks({ [who]: hiccup })
    await connect(site)
    assert.equal(known().handle, 'VelaIRC')
  }
  networks({ [who]: Response.json({ error: 'revoked' }, { status: 401 }) })
  await connect(site)
  assert.equal(known().handle, '')
  assert.match(await (await site.get(`${LINKS}/`)).text(), /isn’t connected any more/)
})

test('X is posted by hand, and never from here', async () => {
  const site = await ready()
  const net = networks()
  const x = (text: string, action: string, more: [string, string][] = []) => write(site, text, action, more, 'x')
  for (const action of ['now', 'schedule']) assert.equal((await x('Hi', action, [['at', String(SOON())]])).status, 404)
  site.sqlite.exec("UPDATE versions SET text = 'Hi' WHERE network = 'x'; UPDATE versions SET state = 'approved', approved = '[\"Hi\",[]]', due = 1 + " + Date.now() + " WHERE network = 'x'")
  await publishDue(site.env, later(1000))
  assert.equal(version(site, 'x').state, 'failed')
  assert.equal((await x('Hi', 'by-hand', [['url', 'https://x.com/somebody/status/1']])).status, 400)
  await x('Hi', 'by-hand', [['url', 'https://x.com/VelaIRCApp/status/12?s=20']])
  assert.equal(version(site, 'x').state, 'posted')
  assert.equal(version(site, 'x').url, 'https://x.com/VelaIRCApp/status/12')
  await site.post([['action', 'undo']], '/post/1/x')
  assert.equal(version(site, 'x').state, 'draft')
  assert.equal(net.asked.length, 0)
})
