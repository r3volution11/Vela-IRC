// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import { html } from './html.ts'
import type { Safe } from './html.ts'
import { LIMITS, postLength } from './lengths.ts'
import { ACCOUNTS } from './networks.ts'
import type { Picture } from './networks.ts'
import { page } from './pages.ts'
import type { Version } from './publish.ts'

export interface Post { id: number; title: string; campaign: string; notes: string; created: number }
export interface ShortLink { slug: string; source: string; title: string }
export interface AccountState { network: string; setUp: boolean; handle: string; problem: string }

const TOLD: Record<string, string> = {
  saved: 'Saved.', deleted: 'Deleted.', unscheduled: 'Unscheduled. It’s a draft again.', scheduled: 'Approved and scheduled.',
  tested: 'Checked.',
}
const note = (what: string | null | undefined, problem = '') =>
  html`${what && TOLD[what] ? html`<p class="note" role="status">${TOLD[what]}</p>` : ''}${problem ? html`<p class="note bad" role="alert">${problem}</p>` : ''}`

/** A moment, in UTC until the script puts it in the visitor's time zone. */
const time = (at: number): Safe =>
  html`<time datetime="${new Date(at).toISOString()}" data-at="${at}">${new Date(at).toISOString().slice(0, 16).replace('T', ' ')} UTC</time>`

const who = (editor: string) => (editor === 'you' ? 'you' : 'your assistant')

function state(one: Version): Safe {
  if (one.state === 'approved') return html`Scheduled for ${time(one.due)}`
  if (one.state === 'posted') return html`Posted ${time(one.posted)}`
  if (one.state === 'sending') return html`Posting now`
  if (one.state === 'failed') return html`<span class="bad-text">⚠ Not posted</span>`
  if (one.state === 'unsure') return html`<span class="bad-text">⚠ Check whether it posted</span>`
  return html`${one.text ? 'Draft' : 'Nothing written'}`
}

export function postsPage(all: { post: Post; versions: Version[] }[], told: string | null, problem = ''): Response {
  const next = (versions: Version[]) => Math.min(...versions.filter((one) => one.state === 'approved').map((one) => one.due))
  const trouble = all.filter(({ versions }) => versions.some((one) => one.state === 'failed' || one.state === 'unsure'))
  const scheduled = all.filter((one) => !trouble.includes(one) && Number.isFinite(next(one.versions))).sort((a, b) => next(a.versions) - next(b.versions))
  const done = all.filter((one) => !trouble.includes(one) && !scheduled.includes(one) && one.versions.some((version) => version.state === 'posted' || version.state === 'sending')
    && one.versions.every((version) => version.state !== 'draft' || !version.text))
  const drafts = all.filter((one) => ![...trouble, ...scheduled, ...done].includes(one))
  const group = (title: string, some: typeof all) => some.length ? html`<h2>${title}</h2><div class="scroll"><table><thead><tr><th>Post${Object.values(ACCOUNTS).map(({ label }) => html`<th style="width:27%">${label}`)}</tr></thead>
<tbody>${some.map(({ post, versions }) => html`<tr><td><a class="short" style="white-space:normal" href="/post/${post.id}">${post.title}</a>${post.campaign ? html`<small>${post.campaign}</small>` : ''}</td>${Object.keys(ACCOUNTS).map((network) => {
    const one = versions.find((version) => version.network === network)
    return html`<td>${one ? state(one) : ''}</td>`
  })}</tr>`)}</tbody></table></div>` : ''
  return page('Posts', '/posts', html`<h1>Posts</h1>${note(told, problem)}
${group('Needs You', trouble)}${group('Scheduled', scheduled)}${group('Drafts', drafts)}${group('Posted', done)}
${all.length ? '' : html`<p>No posts yet.</p>`}
<h2>New Post</h2><form class="stack" method="post"><label>Title<small>Only you see it.</small><input type="text" name="title" required maxlength="120"></label>
<label>Campaign<small>Its short links show up beside what you write.</small><input type="text" name="campaign" maxlength="60" autocapitalize="none" autocomplete="off"></label><div><button class="main">Create</button></div></form>`, problem ? 400 : 200)
}

function card(post: Post, one: Version, history: Version[], links: ShortLink[], clicks: number | undefined, known: AccountState | undefined, typed: string | undefined): Safe {
  const { label, handle, auto } = ACCOUNTS[one.network]
  const words = typed ?? one.text
  const past = history.filter((old) => old.network === one.network)
  const mine = links.filter((link) => link.source === one.network || !link.source)
  const open = one.state === 'draft' || one.state === 'failed'
  return html`<section class="card" id="${one.network}"><h2>${label} <span class="soft">@${handle}</span></h2>
<p class="row"><strong>${state(one)}</strong>${one.text ? html`<span class="soft">Written by ${who(one.editor)}, ${time(one.edited)}</span>` : ''}</p>
${one.problem ? html`<p class="bad-text">${one.problem}</p>` : ''}
${open ? html`<form class="stack" method="post" action="/post/${post.id}/${one.network}" data-version>
<input type="hidden" name="rev" value="${one.rev}"><input type="hidden" name="at">
<label>Text<textarea name="text" rows="9" data-network="${one.network}" data-limit="${LIMITS[one.network]}" id="text-${one.network}">${words}</textarea></label>
<div class="row"><span class="soft" data-count="text-${one.network}">${postLength(words, one.network)} of ${LIMITS[one.network]}</span>${mine.map((link) => html`<button type="button" class="small" data-script hidden data-insert="https://go.velairc.app/${link.slug}" data-into="text-${one.network}">Add go.velairc.app/${link.slug}</button>`)}</div>
<div class="row"><button name="action" value="save">Save</button></div>
${auto ? html`<fieldset data-script hidden><legend>Approve</legend><div class="row"><input type="datetime-local" data-when aria-label="When to post on ${label}"><button class="main" name="action" value="schedule">Approve and Schedule</button><button name="action" value="now" data-sure="Post this on ${label} now?">Approve and Post Now</button></div>
<small>Times are in <span data-zone>your time zone</span>.</small></fieldset>` : html`<fieldset data-script hidden><legend>Post It Yourself</legend><div class="row"><button type="button" data-copy-from="text-${one.network}">Copy Text</button><button type="button" class="main" data-compose="text-${one.network}">Open X With This Text</button></div>
<small>Check that X says @${handle} before you post. Pictures and their descriptions have to be added there.</small></fieldset>
<label>Its address on X<small>Optional, once it’s posted.</small><input type="text" name="url" inputmode="url" autocapitalize="none" autocomplete="off" placeholder="https://x.com/${handle}/status/…"></label><div><button name="action" value="by-hand">Mark as Posted</button></div>`}
${!auto || known?.handle ? '' : html`<p class="soft">Not connected yet, so you can write but not schedule. <a href="/accounts">Accounts</a></p>`}</form>`
  : html`<div class="said">${one.text}</div><form method="post" class="row" action="/post/${post.id}/${one.network}">
${one.state === 'approved' ? html`<button name="action" value="unschedule">Unschedule</button><span class="soft">Unschedule it to change it.</span>` : ''}
${one.state === 'posted' ? html`<a class="button" href="${one.url}" target="_blank" rel="noreferrer">Open on ${label}</a>${clicks === undefined ? '' : html`<span class="soft">${clicks} ${clicks === 1 ? 'click' : 'clicks'} on its short link</span>`}${auto ? '' : html`<button name="action" value="undo">Not Posted After All</button>`}` : ''}
${one.state === 'unsure' ? html`<p class="soft">Look at <a href="${ACCOUNTS[one.network].page}" target="_blank" rel="noreferrer">@${handle}</a> first, so it doesn’t go out twice.</p><button name="action" value="was-posted">It Posted</button><button name="action" value="not-posted">It Didn’t: Back to Draft</button>` : ''}</form>`}
${past.length ? html`<details><summary>Earlier Versions</summary>${past.map((old) => html`<div class="old"><p class="soft">Written by ${who(old.editor)}, ${time(old.edited)}</p><div class="said">${old.text}</div>${open ? html`<button type="button" class="small" data-script hidden data-restore="${old.text}" data-into="text-${one.network}">Use This</button>` : ''}</div>`)}</details>` : ''}</section>`
}

export function postPage(post: Post, versions: Version[], history: Version[], pictures: Picture[], links: ShortLink[], clicks: Map<string, number>, known: AccountState[], more: { told?: string | null; problem?: string; network?: string; typed?: string }): Response {
  const fixed = versions.some((one) => one.state === 'approved' || one.state === 'sending')
  const tried = more.told === 'tried' && versions.some((one) => one.state === 'posted') ? html`<p class="note" role="status">See below for how it went.</p>` : ''
  return page(post.title, '', html`<p><a href="/posts">All Posts</a></p><h1>${post.title}</h1>${note(more.told, more.problem)}${tried}
<div class="cards">${Object.keys(ACCOUNTS).map((network) => {
    const one = versions.find((version) => version.network === network)
    return one ? card(post, one, history, links, clicks.get(network), known.find((each) => each.network === network), more.network === network ? more.typed : undefined) : ''
  })}</div>
<p class="soft">Leave a network’s text empty to skip it. ${post.campaign ? html`<a href="/new?${new URLSearchParams({ campaign: post.campaign, title: post.title })}">Make Short Links for This Post</a>` : 'Give the post a campaign below to see its short links here.'}</p>
<h2>Pictures</h2><form class="stack" method="post" action="/post/${post.id}/pictures" enctype="multipart/form-data">
${pictures.map((picture, i) => html`<div class="picture"><img src="/picture/${picture.id}" alt="${picture.alt}">${fixed ? html`<p>${picture.alt}</p>` : html`<div><label>What picture ${i + 1} shows<textarea name="alt-${picture.id}" rows="3" maxlength="1000">${picture.alt}</textarea></label><p><button class="small" name="remove" value="${picture.id}">Remove Picture ${i + 1}</button></p></div>`}</div>`)}
${fixed ? html`<p class="soft">${pictures.length ? 'Unschedule the post to change its pictures.' : 'No pictures. Unschedule the post to add one.'}</p>` : html`${pictures.length < 4 ? html`<label>Add a picture<small>PNG, JPEG or WebP, up to 5 MB. Both networks get the same pictures.</small><input type="file" name="file" accept="image/png,image/jpeg,image/webp"></label>
<label>What it shows<small>Read out to people who can’t see it. Needed before you approve.</small><textarea name="alt" rows="2" maxlength="1000"></textarea></label>` : ''}<div><button name="save" value="1">Save Pictures</button></div>`}</form>
<h2>About This Post</h2><form class="stack" method="post"><label>Title<input type="text" name="title" required maxlength="120" value="${post.title}"></label>
<label>Campaign<input type="text" name="campaign" maxlength="60" autocapitalize="none" autocomplete="off" value="${post.campaign}"></label>
<label>Notes<small>When to post it, what’s wrong with it, anything. Never posted.</small><textarea name="notes" rows="4" maxlength="4000">${post.notes}</textarea></label>
<div class="row"><button name="action" value="save">Save</button><button name="action" value="delete" formnovalidate data-sure="Delete this post and its drafts?">Delete</button></div></form>`, more.problem ? 400 : 200)
}

export function accountsPage(all: AccountState[], told: string | null, problem = ''): Response {
  return page('Accounts', '/accounts', html`<h1>Accounts</h1>${note(told, problem)}
<p>Posts to Mastodon go out from here. Posts to X are yours to make: X charges for anything else.</p>
${all.map(({ network, setUp, handle, problem: wrong }) => {
    const { label, handle: ours, page: to } = ACCOUNTS[network]
    return html`<h2>${label}</h2><p>${!setUp ? 'Not set up yet: its keys aren’t in Cloudflare.' : handle ? html`Connected as <a href="${to}" target="_blank" rel="noreferrer">@${handle}</a>.` : html`Not connected yet. It has to be @${ours}.`}</p>
${wrong ? html`<p class="bad-text">⚠ ${wrong}</p>` : ''}
${setUp ? html`<form method="post" action="/accounts/${network}/test"><button${handle ? '' : html` class="main"`}>${handle ? 'Check It Works' : `Connect ${label}`}</button></form>` : ''}`
  })}`, problem ? 400 : 200)
}
