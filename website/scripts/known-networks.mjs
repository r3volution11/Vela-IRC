// The networks Vela knows, read from the app's own list
// (Packages/VelaKit/Sources/VelaCore/Discovery/KnownNetworks.swift), so the
// join page names a network exactly as Vela does. scripts/generate.mjs
// writes the result to _generated/known-networks.json; the tests read the
// Swift file through here too.

export const KNOWN_NETWORKS_SOURCE = 'Packages/VelaKit/Sources/VelaCore/Discovery/KnownNetworks.swift'

/** Swift string literal contents → text. */
const unescape = (text) => text.replace(/\\(["\\])/g, '$1')

/**
 * Each `KnownNetwork(…)` in `KnownNetworks.all`: its name, the address Vela
 * connects to, its port, the domain its servers are under (which is how a
 * server's address finds its network), its website, and whether its
 * certificates are self-signed (Vela accepts EFnet's). Throws when the
 * file has changed shape, rather than returning a short list.
 */
export function parseKnownNetworks(swift) {
  const start = swift.indexOf('public static let all: [KnownNetwork] = [')
  if (start < 0) throw new Error(`couldn't find KnownNetworks.all in ${KNOWN_NETWORKS_SOURCE}`)
  // The array literal ends at the first line holding only `]` at its indent.
  const end = swift.indexOf('\n    ]\n', start)
  if (end < 0) throw new Error(`couldn't find the end of KnownNetworks.all in ${KNOWN_NETWORKS_SOURCE}`)
  // Comment lines go first: they quote addresses and ports from the networks' sites.
  const body = swift.slice(start, end).replace(/^\s*\/\/.*$/gm, '')

  const blocks = body.split(/\bKnownNetwork\(/).slice(1)
  const networks = blocks.map((block, index) => {
    const string = (key) => {
      const match = block.match(new RegExp(`\\b${key}:\\s*"((?:[^"\\\\]|\\\\.)*)"`))
      return match ? unescape(match[1]) : undefined
    }
    const name = string('name')
    const host = string('host')
    const domain = string('domain')
    const website = block.match(/\bwebsite:\s*url\("([^"]+)"\)/)?.[1]
    const port = Number(block.match(/\bport:\s*(\d+)/)?.[1] ?? 6697)
    // Self-signed certificates Vela accepts (EFnet): other clients may need telling.
    const selfSigned = /\ballowsInvalidCertificates:\s*true\b/.test(block)
    if (!name || !host || !domain || !website) {
      throw new Error(`network ${index + 1} in KnownNetworks.all is missing its name, host, domain or website`)
    }
    if (host !== domain && !host.endsWith(`.${domain}`)) {
      throw new Error(`${name}'s host ${host} isn't under its domain ${domain}`)
    }
    if (!/^https:\/\//.test(website)) throw new Error(`${name}'s website isn't https: ${website}`)
    return { name, host, port, domain: domain.toLowerCase(), website, selfSigned }
  })
  if (networks.length < 3) throw new Error(`only ${networks.length} networks found in KnownNetworks.all; has it changed shape?`)
  return networks
}
