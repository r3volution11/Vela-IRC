// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Reads and drafts posts from a terminal, for working on them together:
//   node tools/posts.mjs list [--local]
//   node tools/posts.mjs show 3
//   node tools/posts.mjs write draft.json
// draft.json holds {"id": 3, "title", "campaign", "notes", "x", "mastodon"}.
// Without an id it makes a new post, and what it leaves out stays as it is.
// It only ever changes drafts. Approving happens on the page, by a person.

import { execFileSync } from 'node:child_process'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

const quote = (value) => `'${String(value).replace(/'/g, "''")}'`

/** The SQL for a draft file. Kept apart so the tests can run it. */
export function writeSql(draft, now = Date.now()) {
  const sql = []
  const fresh = draft.id === undefined
  if (fresh && !draft.title) throw new Error('A new post needs a title.')
  if (!fresh && !Number.isInteger(draft.id)) throw new Error('The id has to be a number.')
  const id = fresh ? '(SELECT MAX(id) FROM posts)' : String(draft.id)
  if (fresh) {
    sql.push(`INSERT INTO posts (title, campaign, notes, created) VALUES (${quote(draft.title)}, ${quote(draft.campaign ?? '')}, ${quote(draft.notes ?? '')}, ${now});`)
    for (const network of ['x', 'mastodon']) sql.push(`INSERT INTO versions (post, network, edited) VALUES (${id}, '${network}', ${now});`)
  } else {
    for (const field of ['title', 'campaign', 'notes']) if (draft[field] !== undefined) sql.push(`UPDATE posts SET ${field} = ${quote(draft[field])} WHERE id = ${id};`)
  }
  for (const network of ['x', 'mastodon']) {
    if (draft[network] === undefined) continue
    sql.push(`UPDATE versions SET text = ${quote(draft[network].trim())}, rev = rev + 1, editor = 'assistant', edited = ${now}, state = 'draft', problem = '' WHERE post = ${id} AND network = '${network}' AND state IN ('draft', 'failed');`)
  }
  return sql.join('\n')
}

function run(args) {
  const where = process.argv.includes('--local') ? '--local' : '--remote'
  const out = execFileSync('npx', ['wrangler', 'd1', 'execute', 'vela-links', where, '--json', ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] })
  return JSON.parse(out.slice(out.indexOf('['))).at(-1).results ?? []
}

const when = (at) => (at ? new Date(at).toLocaleString() : '')

function main() {
  const [what, which] = process.argv.slice(2).filter((one) => !one.startsWith('--'))
  if (what === 'list') {
    for (const one of run(['--command', 'SELECT posts.id, title, campaign, network, state, due, problem FROM posts JOIN versions ON post = posts.id ORDER BY posts.id, network DESC'])) {
      console.log(`${one.id}  ${one.title} (${one.campaign})  ${one.network}: ${one.state} ${when(one.due)} ${one.problem}`)
    }
  } else if (what === 'show' && /^\d+$/.test(which ?? '')) {
    for (const one of run(['--command', `SELECT title, notes, network, state, editor, edited, due, url, problem, text FROM posts JOIN versions ON post = posts.id WHERE posts.id = ${which} ORDER BY network DESC`])) {
      console.log(`== ${one.title}, ${one.network}: ${one.state} ${when(one.due)} ${one.url} ${one.problem}\n   written by ${one.editor}, ${when(one.edited)}\n\n${one.text}\n`)
      if (one.network === 'mastodon' && one.notes) console.log(`-- Notes\n${one.notes}`)
    }
  } else if (what === 'write' && which) {
    const folder = mkdtempSync(join(tmpdir(), 'vela-posts-'))
    try {
      writeFileSync(join(folder, 'write.sql'), writeSql(JSON.parse(readFileSync(which, 'utf8'))))
      run(['--file', join(folder, 'write.sql')])
      console.log('Written. Text that’s scheduled or posted was left alone; "show" has what’s there now.')
    } finally {
      rmSync(folder, { recursive: true })
    }
  } else {
    console.log('list, show <id> or write <file.json>, with --local for the database on this Mac')
    process.exitCode = 1
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) main()
