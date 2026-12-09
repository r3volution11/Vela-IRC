// Checks what the join page (/join/) makes of a channel link, and that it
// knows networks exactly as the app's KnownNetworks.swift does.
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { KNOWN_NETWORKS_SOURCE, parseKnownNetworks } from './known-networks.mjs'
import {
  isValidChannel,
  isValidHost,
  networkFor,
  parseJoinLink,
  type JoinResult,
  type KnownNetwork,
} from '../.vitepress/theme/joinLink.ts'

const networks: KnownNetwork[] = parseKnownNetworks(readFileSync(new URL(`../../${KNOWN_NETWORKS_SOURCE}`, import.meta.url), 'utf8'))

/** The link a page at `/join/<query>` reads, as a browser splits it into search and hash. */
function join(query: string): JoinResult {
  const url = new URL(`https://velairc.app/join/${query}`)
  return parseJoinLink(url.search, url.hash, networks)
}

function linkOf(query: string) {
  const result = join(query)
  assert.equal(result.kind, 'link', `${query} → ${JSON.stringify(result)}`)
  return result.kind === 'link' ? result.link : (undefined as never)
}

function problemsOf(query: string) {
  const result = join(query)
  assert.equal(result.kind, 'invalid', `${query} → ${JSON.stringify(result)}`)
  return result.kind === 'invalid' ? result.problems : []
}

test('the known networks come from KnownNetworks.swift', () => {
  const names = networks.map((network) => network.name)
  for (const name of ['Libera.Chat', 'OFTC', 'Rizon', 'EFnet', 'hackint', 'Ergo Testnet', 'Ergo']) assert.ok(names.includes(name), name)
  const libera = networks.find((network) => network.name === 'Libera.Chat')
  assert.deepEqual(libera, {
    name: 'Libera.Chat',
    host: 'irc.libera.chat',
    port: 6697,
    domain: 'libera.chat',
    website: 'https://libera.chat',
    selfSigned: false,
  })
  assert.equal(networks.find((network) => network.name === 'EFnet')?.selfSigned, true)
})

test('a channel link names its network from the server, as Vela does', () => {
  const link = linkOf('?server=irc.libera.chat&channel=%23vela')
  assert.equal(link.network?.name, 'Libera.Chat')
  assert.equal(link.host, 'irc.libera.chat')
  assert.equal(link.port, 6697)
  assert.equal(link.channel, '#vela')
  assert.equal(link.velaURL, 'vela://join?server=irc.libera.chat&channel=%23vela')
  assert.equal(link.ircURL, 'ircs://irc.libera.chat:6697/#vela')

  // Any server under the network's domain, the most specific domain first.
  assert.equal(linkOf('?server=irc.eu.libera.chat&channel=%23vela').network?.name, 'Libera.Chat')
  assert.equal(linkOf('?server=IRC.Libera.Chat&channel=%23vela').network?.name, 'Libera.Chat')
  assert.equal(linkOf('?server=testnet.ergo.chat&channel=%23ergo').network?.name, 'Ergo Testnet')
  assert.equal(linkOf('?server=irc.ergo.chat&channel=%23ergo').network?.name, 'Ergo')
})

test("a look-alike server isn't the network it imitates", () => {
  for (const host of ['irc.libera.chat.example.com', 'evil-libera.chat', 'libera.chat-irc.net', 'irclibera.chat', '203.0.113.7']) {
    assert.equal(networkFor(host, networks), null, host)
  }
  // A network's name in the link is ignored: only the server counts.
  const link = linkOf('?server=irc.example.net&channel=%23vela&network=Libera.Chat')
  assert.equal(link.network, null)
  assert.equal(link.host, 'irc.example.net')
})

test('ports: optional, 1 to 65535, 6697 by default', () => {
  assert.equal(linkOf('?server=irc.example.net:6697&channel=%23a').port, 6697)
  const custom = linkOf('?server=irc.example.net:7000&channel=%23a')
  assert.equal(custom.port, 7000)
  assert.equal(custom.velaURL, 'vela://join?server=irc.example.net:7000&channel=%23a')
  assert.equal(custom.ircURL, 'ircs://irc.example.net:7000/#a')
  assert.equal(linkOf('?server=irc.example.net:1&channel=%23a').port, 1)
  assert.equal(linkOf('?server=irc.example.net:65535&channel=%23a').port, 65535)
  for (const port of ['0', '65536', '99999', '', 'abc', '-1', '66.5', '+6697', '123456']) {
    assert.deepEqual(problemsOf(`?server=irc.example.net:${port}&channel=%23a`), ['port-invalid'], port)
  }
})

test('servers: a DNS name or an IPv4 address', () => {
  for (const host of ['irc.libera.chat', 'localhost', 'a', 'irc-1.example.net', '203.0.113.7', '0.0.0.0', 'x'.repeat(253)]) {
    assert.equal(isValidHost(host), true, host)
  }
  for (const host of ['', 'x'.repeat(254), 'irc_libera.chat', 'irc.libera.chat/', 'ex ample.net', '-irc.net', 'irc.net-', '.irc.net', 'irc.net.', '256.1.1.1', '1.2.3', '01.2.3.4', '[::1]', '::1', 'irc.libéra.chat', 'irc.libera.chat<script>']) {
    assert.equal(isValidHost(host), false, host)
  }
  assert.deepEqual(problemsOf('?server=%3Cscript%3Ealert(1)%3C%2Fscript%3E&channel=%23vela'), ['server-invalid'])
  assert.deepEqual(problemsOf('?server=irc.example.net:6697:7000&channel=%23vela'), ['port-invalid'])
})

test('channels: the full name, with # added when it has no prefix', () => {
  assert.equal(linkOf('?server=irc.libera.chat&channel=vela').channel, '#vela')
  assert.equal(linkOf('?server=irc.libera.chat&channel=%23%23programming').channel, '##programming')
  assert.equal(linkOf('?server=irc.libera.chat&channel=%26local').channel, '&local')
  assert.equal(linkOf('?server=irc.libera.chat&channel=%2Bmodeless').channel, '+modeless')
  assert.equal(linkOf('?server=irc.libera.chat&channel=!ABCDEsafe').channel, '!ABCDEsafe')
  // A + is a plus sign, not a space, as in Vela.
  assert.equal(linkOf('?server=irc.libera.chat&channel=%23c+%2B').channel, '#c++')
  assert.equal(linkOf('?server=irc.libera.chat&channel=%23caf%C3%A9').channel, '#café')
  assert.equal(linkOf('?server=irc.libera.chat&channel=%23caf%C3%A9').velaURL, 'vela://join?server=irc.libera.chat&channel=%23caf%C3%A9')
  assert.equal(linkOf('?server=irc.libera.chat&channel=%23%23programming').ircURL, 'ircs://irc.libera.chat:6697/##programming')

  for (const channel of ['#', '#a b', '#a,b', '#a\u0007', '#a\u202eb', `#${'x'.repeat(200)}`]) {
    assert.equal(isValidChannel(channel), false, JSON.stringify(channel))
  }
  assert.deepEqual(problemsOf('?server=irc.libera.chat&channel=%23a%20b'), ['channel-invalid'])
  assert.deepEqual(problemsOf('?server=irc.libera.chat&channel=%23'), ['channel-invalid'])
})

test("a raw # (channel=#vela) comes back from the hash", () => {
  assert.equal(linkOf('?server=irc.libera.chat&channel=#vela').channel, '#vela')
  assert.equal(linkOf('?server=irc.libera.chat&channel=##programming').channel, '##programming')
  assert.equal(linkOf('?server=irc.libera.chat&channel=#rock&roll').channel, '#rock&roll')
  // The rest of the query after a raw # is in the hash too.
  const reordered = linkOf('?channel=#vela&server=irc.libera.chat:7000')
  assert.equal(reordered.channel, '#vela')
  assert.equal(reordered.host, 'irc.libera.chat')
  assert.equal(reordered.port, 7000)
  // A hash on an encoded link is only a hash.
  assert.equal(linkOf('?server=irc.libera.chat&channel=%23vela#top').channel, '#vela')
})

test('missing, repeated and unreadable parts', () => {
  assert.deepEqual(join(''), { kind: 'none' })
  assert.deepEqual(join('?'), { kind: 'none' })
  assert.deepEqual(join('?utm_source=x'), { kind: 'none' })
  assert.deepEqual(problemsOf('?channel=%23vela'), ['server-missing'])
  assert.deepEqual(problemsOf('?server=irc.libera.chat'), ['channel-missing'])
  assert.deepEqual(problemsOf('?server=irc.libera.chat&channel='), ['channel-missing'])
  assert.deepEqual(problemsOf('?server=&channel=%23vela'), ['server-missing'])
  // Two servers could mean two different things to two readers: neither is used.
  assert.deepEqual(problemsOf('?server=irc.libera.chat&server=irc.example.net&channel=%23vela'), ['repeated'])
  assert.deepEqual(problemsOf('?server=irc.libera.chat&channel=%23vela&channel=%23other'), ['repeated'])
  assert.deepEqual(problemsOf('?server=irc.libera.chat&channel=%E0%A4%A'), ['unreadable', 'channel-missing'])
})
