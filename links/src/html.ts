// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/** HTML that is already safe to put on a page. */
export class Safe {
  readonly text: string
  constructor(text: string) {
    this.text = text
  }
}

const put = (value: unknown): string => {
  if (value instanceof Safe) return value.text
  if (Array.isArray(value)) return value.map(put).join('')
  if (value === null || value === undefined || value === false || value === true) return ''
  return String(value).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)
}

/** A page's markup. Everything put into it is escaped unless it came from here. */
export const html = (strings: TemplateStringsArray, ...values: unknown[]): Safe =>
  new Safe(strings.map((string, i) => string + (i < values.length ? put(values[i]) : '')).join(''))
