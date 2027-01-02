// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// The parts of Cloudflare's API the Worker uses.

export interface Statement {
  bind(...values: unknown[]): Statement
  first<T>(): Promise<T | null>
  all<T>(): Promise<{ results: T[] }>
  run(): Promise<unknown>
}

export interface Env {
  DB: { prepare(sql: string): Statement; batch(statements: Statement[]): Promise<unknown> }
}

export interface Context {
  waitUntil(work: Promise<unknown>): void
  /** Set only when Cloudflare Access signed the visitor in. */
  access?: { aud: string }
}

export interface Link {
  slug: string
  destination: string
  source: string
  campaign: string
  created: string
  enabled: number
  title: string
  notes: string
  medium: string
  checked: string
  status: number
}
