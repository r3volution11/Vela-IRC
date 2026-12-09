// Channel links: https://velairc.app/join/?server=<host>[:<port>]&channel=<name>
//
// What /join/ (components/JoinChannel.vue) makes of one, kept free of the DOM
// and of VitePress so scripts/join-link.test.ts can check it with plain Node.
//
// - server: a DNS name (letters, digits, `-` and `.`, up to 253 characters)
//   or an IPv4 address, with `:port` (1–65535) when it isn't 6697. Always TLS.
// - channel: the full name, percent-encoded (`%23vela`). One that doesn't
//   start with #, &, + or ! gets a #. Written raw (`channel=#vela`), the
//   browser files it under the hash, and it's put back.
// - A link never names its network. The page names it from the server's
//   address with Vela's own list of networks (KnownNetworks.swift, through
//   _generated/known-networks.json), so a link can't pass itself off as one.

export const DEFAULT_PORT = 6697
export const CHANNEL_PREFIXES = '#&+!'
/** Longer than any network allows (Libera.Chat: 50), short enough to show. */
export const MAX_CHANNEL_LENGTH = 200

export type KnownNetwork = {
  name: string
  host: string
  port: number
  domain: string
  website: string
  /** Its certificates are self-signed (EFnet): Vela accepts them, other clients may not. */
  selfSigned: boolean
}

export type JoinLink = {
  /** Lowercase. */
  host: string
  port: number
  channel: string
  /** The network Vela knows the server as, or null for one it doesn't. */
  network: KnownNetwork | null
  /** Opens the channel in Vela: a universal link on its own site doesn't. */
  velaURL: string
  /** The same channel for any other IRC client. */
  ircURL: string
}

export type JoinProblem =
  | 'server-missing'
  | 'server-invalid'
  | 'port-invalid'
  | 'channel-missing'
  | 'channel-invalid'
  | 'repeated'
  | 'unreadable'

export type JoinResult =
  | { kind: 'none' }
  | { kind: 'invalid'; problems: JoinProblem[] }
  | { kind: 'link'; link: JoinLink }

const PARAMS = ['server', 'channel']

/** `a=1&b=2` → pairs, percent-decoded. A `+` stays a plus sign, as in Vela. */
function pairs(text: string): { pairs: [string, string][]; unreadable: boolean } {
  const result: [string, string][] = []
  let unreadable = false
  for (const piece of text.split('&')) {
    if (!piece) continue
    const at = piece.indexOf('=')
    const rawKey = at < 0 ? piece : piece.slice(0, at)
    const rawValue = at < 0 ? '' : piece.slice(at + 1)
    try {
      result.push([decodeURIComponent(rawKey), decodeURIComponent(rawValue)])
    } catch {
      unreadable = true
    }
  }
  return { pairs: result, unreadable }
}

/**
 * The server and channel a link's query (and hash) give, before checking
 * them. A raw `#` in `channel=#vela` ends the query, so an empty channel is
 * filled from the hash, along with any `server=` written after it there
 * (`channel=#vela&server=irc.libera.chat`).
 */
export function readParams(search: string, hash: string): {
  values: Map<string, string[]>
  unreadable: boolean
} {
  const query = pairs(search.replace(/^\?/, ''))
  const values = new Map<string, string[]>()
  const add = (key: string, value: string) => {
    if (!PARAMS.includes(key)) return
    values.set(key, [...(values.get(key) ?? []), value])
  }
  for (const [key, value] of query.pairs) add(key, value)
  let unreadable = query.unreadable

  const channels = values.get('channel')
  const fragment = hash.replace(/^#/, '')
  if (channels?.length === 1 && channels[0] === '' && fragment) {
    // `#rock&roll` is one channel; `#vela&server=…` is a channel, then more of the query.
    const pieces = fragment.split('&')
    let channel = pieces.shift() ?? ''
    while (pieces.length && !/^(server|channel)=/.test(pieces[0])) channel += '&' + pieces.shift()
    try {
      values.set('channel', ['#' + decodeURIComponent(channel)])
    } catch {
      unreadable = true
    }
    const rest = pairs(pieces.join('&'))
    for (const [key, value] of rest.pairs) add(key, value)
    unreadable ||= rest.unreadable
  }
  return { values, unreadable }
}

/** An IPv4 address in dotted decimal: four numbers 0–255, without leading zeros. */
export function isIPv4(host: string): boolean {
  const parts = host.split('.')
  return parts.length === 4 && parts.every((part) => /^(0|[1-9]\d{0,2})$/.test(part) && Number(part) <= 255)
}

/**
 * A server address a link may name: an IPv4 address, or a DNS name of
 * letters, digits, `-` and `.`, up to 253 characters, starting and ending
 * with a letter or digit. All digits and dots must be a real IPv4 address.
 */
export function isValidHost(host: string): boolean {
  if (host.length < 1 || host.length > 253) return false
  if (!/^[A-Za-z0-9.-]+$/.test(host)) return false
  if (/^[0-9.]+$/.test(host)) return isIPv4(host)
  return /^[A-Za-z0-9](.*[A-Za-z0-9])?$/.test(host)
}

/** A channel name with its prefix: # added when it has none of #, &, + or !. */
export function normalizedChannel(name: string): string {
  return CHANNEL_PREFIXES.includes(name.charAt(0)) ? name : '#' + name
}

/**
 * Whether a channel name (prefix included) can be one: something after the
 * prefix, and no spaces, commas, control characters or text-direction
 * marks, which could make it read as something else.
 */
export function isValidChannel(channel: string): boolean {
  if (channel.length < 2 || channel.length > MAX_CHANNEL_LENGTH) return false
  if (!CHANNEL_PREFIXES.includes(channel.charAt(0))) return false
  return !/[\s,\u0000-\u001f\u007f-\u009f\u200e\u200f\u202a-\u202e\u2066-\u2069]/.test(channel)
}

/**
 * The network Vela knows a server as: the most specific domain that covers
 * its address ("testnet.ergo.chat" before "ergo.chat"), as
 * KnownNetworks.network(forHosts:) does in the app. Never an IPv4 address.
 */
export function networkFor(host: string, networks: readonly KnownNetwork[]): KnownNetwork | null {
  const name = host.toLowerCase()
  if (!name || isIPv4(name)) return null
  let best: KnownNetwork | null = null
  for (const network of networks) {
    const covers = name === network.domain || name.endsWith('.' + network.domain)
    if (covers && (!best || network.domain.length > best.domain.length)) best = network
  }
  return best
}

/** `ircs://irc.libera.chat:6697/#vela`, the form most IRC clients open. */
export function ircURL(host: string, port: number, channel: string): string {
  const name = encodeURIComponent(channel).replace(/%23/g, '#').replace(/%26/g, '&').replace(/%2B/g, '+')
  return `ircs://${host}:${port}/${name}`
}

/** `vela://join?server=irc.libera.chat&channel=%23vela`, with `:port` when it isn't 6697. */
export function velaURL(host: string, port: number, channel: string): string {
  const server = port === DEFAULT_PORT ? host : `${host}:${port}`
  return `vela://join?server=${server}&channel=${encodeURIComponent(channel)}`
}

/** What a channel link says, from `location.search` and `location.hash`. */
export function parseJoinLink(search: string, hash: string, networks: readonly KnownNetwork[]): JoinResult {
  const { values, unreadable } = readParams(search, hash)
  if (!values.size && !unreadable) return { kind: 'none' }

  const problems: JoinProblem[] = []
  if (unreadable) problems.push('unreadable')
  if ([...values.values()].some((list) => list.length > 1)) problems.push('repeated')

  const server = values.get('server')?.[0] ?? ''
  let host = ''
  let port = DEFAULT_PORT
  if (!server) {
    problems.push('server-missing')
  } else {
    const colon = server.indexOf(':')
    host = (colon < 0 ? server : server.slice(0, colon)).toLowerCase()
    const portText = colon < 0 ? null : server.slice(colon + 1)
    if (!isValidHost(host)) problems.push('server-invalid')
    if (portText !== null) {
      port = /^\d{1,5}$/.test(portText) ? Number(portText) : NaN
      if (!(port >= 1 && port <= 65535)) problems.push('port-invalid')
    }
  }

  const rawChannel = values.get('channel')?.[0] ?? ''
  const channel = rawChannel ? normalizedChannel(rawChannel) : ''
  if (!rawChannel) problems.push('channel-missing')
  else if (!isValidChannel(channel)) problems.push('channel-invalid')

  if (problems.length) return { kind: 'invalid', problems }
  return {
    kind: 'link',
    link: {
      host,
      port,
      channel,
      network: networkFor(host, networks),
      velaURL: velaURL(host, port, channel),
      ircURL: ircURL(host, port, channel),
    },
  }
}
