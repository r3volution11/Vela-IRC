// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// How long a post is, as X and Mastodon count it. The page counts as you type
// with LENGTH_SCRIPT, and a test keeps the two the same.

export const LIMITS: Record<string, number> = { x: 280, mastodon: 500 }

const LINK = /https?:\/\/[^\s]*[^\s.,;:!?)\]]/gi
/** X also makes a link of a bare address, such as velairc.app. */
const BARE = /(?<![\w@./-])(?:[a-z0-9-]+\.)+(?:app|com|net|org|io|dev|chat|me|social|tv|co)(?![\w-])(?:\/[^\s]*[^\s.,;:!?)\]])?/gi

export function hasLink(text: string, network: string): boolean {
  return text.search(LINK) >= 0 || (network === 'x' && text.search(BARE) >= 0)
}

export function postLength(text: string, network: string): number {
  const link = 'x'.repeat(23)
  let plain = text.trim().replace(LINK, link)
  if (network === 'x') plain = plain.replace(BARE, link)
  // Mastodon doesn't count the server in @name@server.
  else plain = plain.replace(/(@\w+)@[\w.-]+\w/g, '$1')
  let total = 0
  for (const { segment } of new Intl.Segmenter('en', { granularity: 'grapheme' }).segment(plain)) {
    if (network !== 'x') total += 1
    else if (/\p{Extended_Pictographic}|\p{Regional_Indicator}/u.test(segment)) total += 2
    else for (const one of segment) total += /[\u0000-\u10ff\u2000-\u200d\u2010-\u201f\u2032-\u2037]/.test(one) ? 1 : 2
  }
  return total
}

export const LENGTH_SCRIPT = String.raw`
const LINK = /https?:\/\/[^\s]*[^\s.,;:!?)\]]/gi
const BARE = /(?<![\w@./-])(?:[a-z0-9-]+\.)+(?:app|com|net|org|io|dev|chat|me|social|tv|co)(?![\w-])(?:\/[^\s]*[^\s.,;:!?)\]])?/gi
function postLength(text, network) {
  const link = 'x'.repeat(23)
  let plain = text.trim().replace(LINK, link)
  if (network === 'x') plain = plain.replace(BARE, link)
  else plain = plain.replace(/(@\w+)@[\w.-]+\w/g, '$1')
  let total = 0
  for (const { segment } of new Intl.Segmenter('en', { granularity: 'grapheme' }).segment(plain)) {
    if (network !== 'x') total += 1
    else if (/\p{Extended_Pictographic}|\p{Regional_Indicator}/u.test(segment)) total += 2
    else for (const one of segment) total += /[\u0000-\u10ff\u2000-\u200d\u2010-\u201f\u2032-\u2037]/.test(one) ? 1 : 2
  }
  return total
}
`
