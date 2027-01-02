// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import { STYLES } from './assets.ts'
import { Safe, html } from './html.ts'
import { DESTINATIONS, MEDIUMS, NETWORKS, isBroken, placeLabel, target } from './rules.ts'
import type { Link } from './types.ts'

export interface Row extends Link {
  period: number
  previous: number
  scans: number
  total: number
  bots: number
}

export interface Filters {
  q: string
  campaign: string
  place: string
  /** '' is in use; or retired, broken, all. */
  show: string
  sort: string
  days: number
}

const TOLD: Record<string, string> = {
  saved: 'Saved.',
  retired: 'Retired. People who still click land on velairc.app, and nothing more is counted.',
  restored: 'Back in use.',
  deleted: 'Deleted.',
  checked: 'Checked every link in use.',
  used: 'This link has been opened, so it can’t be deleted. Retire it instead.',
  none: 'Tick the links to change first.',
}
const PERIODS = [[7, 'Last 7 days'], [30, 'Last 30 days'], [90, 'Last 90 days'], [0, 'All time']] as const
const period = (days: number) => PERIODS.find(([value]) => value === days)![1]
const number = (value: number) => value.toLocaleString('en-US')
const name = (link: Link) => link.title || link.destination.replace(/^https:\/\//, '').replace(/\/$/, '')
const date = (day: string) => new Date(`${day}T00:00:00Z`).toLocaleDateString('en-US', { timeZone: 'UTC', month: 'short', day: 'numeric' })
const copy = (link: Link) =>
  html`<button type="button" class="small" data-script hidden data-copy="https://go.velairc.app/${link.slug}" aria-label="Copy go.velairc.app/${link.slug}">Copy</button>`
const trouble = (link: Link) =>
  link.status === 0 ? 'The page didn’t answer' : link.status >= 500 ? `The page has an error (${link.status})` : 'The page is gone'
const option = (value: string | number, label: string, chosen: string | number) =>
  html`<option value="${value}"${value === chosen ? html` selected` : ''}>${label}</option>`

export function page(title: string, here: string, body: Safe, status = 200): Response {
  const item = (to: string, label: string) => html`<a href="${to}"${to === here ? html` aria-current="page"` : ''}>${label}</a>`
  const out = html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>${title} · Vela Links</title><style>${new Safe(STYLES)}</style><script src="/app.js" defer></script></head>
<body><header><strong>Vela Links</strong><nav aria-label="Main">${item('/', 'Links')}${item('/campaigns', 'Campaigns')}${item('/posts', 'Posts')}${item('/accounts', 'Accounts')}<a class="button main" href="/new"${here === '/new' ? html` aria-current="page"` : ''}>New Link</a></nav></header>
<main>${body}</main><div id="say" role="status" style="position:absolute;width:1px;height:1px;overflow:hidden"></div></body></html>`
  return new Response(out.text, {
    status,
    headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; img-src 'self' data:; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'same-origin',
    },
  })
}

const told = (what: string | null) => (what && TOLD[what] ? html`<p class="note" role="status">${TOLD[what]}</p>` : '')

function tiles(links: Row[], days: number): Safe {
  const sum = (key: 'period' | 'previous' | 'scans' | 'total' | 'bots') => links.reduce((all, link) => all + link[key], 0)
  const now = sum('period')
  const change = now - sum('previous')
  const compared = !days ? '' : change === 0 ? `Same as the ${days} days before` : `${number(Math.abs(change))} ${change > 0 ? 'more' : 'fewer'} than the ${days} days before`
  return html`<dl class="tiles">
<div><dt>Clicks, ${period(days).toLowerCase()}</dt><dd>${number(now)}</dd><dd class="soft">${compared}</dd></div>
<div><dt>From QR codes</dt><dd>${number(sum('scans'))}</dd><dd class="soft">Part of those clicks</dd></div>
<div><dt>Clicks ever</dt><dd>${number(sum('total'))}</dd></div>
<div><dt>Bots ever</dt><dd>${number(sum('bots'))}</dd><dd class="soft">Previews and programs, not in the clicks</dd></div></dl>`
}

export function listPage(shown: Row[], all: Row[], filters: Filters, query: URLSearchParams, needs = { posts: 0, accounts: 0 }): Response {
  // Only links that exist, so an address can't put words on this page.
  const made = all.filter((link) => query.getAll('made').includes(link.slug)).reverse()
  const broken = all.filter((link) => link.enabled && isBroken(link)).length
  const places = [...new Set(all.map((link) => link.source).filter(Boolean))].sort()
  const campaigns = [...new Set(all.map((link) => link.campaign).filter(Boolean))]
  const csv = new URLSearchParams(Object.entries(filters).map(([key, value]) => [key, String(value)]))
  const filtered = filters.q || filters.campaign || filters.place || filters.show
  return page('Links', '/', html`<h1>Links</h1>
${told(query.get('told'))}
${made.length ? html`<div class="note" role="status"><p><strong>Created</strong></p>${made.map((link) => html`<p><a class="short" href="/link/${link.slug}">go.velairc.app/${link.slug}</a> ${copy(link)} ${link.source ? `for ${placeLabel(link.source)}` : ''}</p>`)}<p><a href="/new?from=${made[0].slug}">Make Another Like This</a></p></div>` : ''}
${broken && filters.show !== 'broken' ? html`<p class="note bad">${broken === 1 ? 'One link leads' : `${broken} links lead`} to a page that isn’t working. <a href="/?show=broken">Show ${broken === 1 ? 'It' : 'Them'}</a></p>` : ''}
${needs.posts ? html`<p class="note bad">${needs.posts === 1 ? 'A post needs' : `${needs.posts} posts need`} you. <a href="/posts">See Posts</a></p>` : ''}${needs.accounts ? html`<p class="note bad">An account isn’t connected any more, so nothing can post there. <a href="/accounts">See Accounts</a></p>` : ''}
${tiles(shown, filters.days)}
<form class="filters" method="get" role="search">
<label>Search<input type="search" name="q" value="${filters.q}" autocapitalize="none"></label>
<label>Campaign<select name="campaign">${option('', 'Any', filters.campaign)}${campaigns.map((one) => option(one, one, filters.campaign))}</select></label>
<label>Place<select name="place">${option('', 'Any', filters.place)}${places.map((one) => option(one, placeLabel(one), filters.place))}</select></label>
<label>Show<select name="show">${[['', 'In use'], ['retired', 'Retired'], ['broken', 'Not working'], ['all', 'All']].map(([value, label]) => option(value, label, filters.show))}</select></label>
<label>Clicks from<select name="days">${PERIODS.map(([value, label]) => option(value, label, filters.days))}</select></label>
${filters.sort ? html`<input type="hidden" name="sort" value="${filters.sort}">` : ''}<button>Search</button></form>
${shown.length ? html`<form method="post"><div class="scroll" tabindex="0" role="region" aria-label="Links"><table>
<caption>${shown.length === 1 ? '1 link' : `${shown.length} links`}, ${filters.sort ? 'most clicked first' : 'newest first'}. ${filters.sort ? html`<a href="/?${new URLSearchParams([...query].filter(([key]) => key !== 'sort' && key !== 'made' && key !== 'told'))}">Newest First</a>` : html`<a href="/?${new URLSearchParams([...[...query].filter(([key]) => key !== 'made' && key !== 'told'), ['sort', 'clicks']])}">Most Clicked First</a>`}${filtered ? html` · <a href="/">Clear Filters</a>` : ''}</caption>
<thead><tr><th><input type="checkbox" id="all" data-script hidden aria-label="Tick every link"><th>Link<th>Place<th>Campaign<th class="n">${period(filters.days)}<th class="n">Ever<th>Created</tr></thead>
<tbody>${shown.map((link) => html`<tr><td><input type="checkbox" name="slug" value="${link.slug}" aria-label="Tick ${link.slug}"></td>
<td><a class="short" href="/link/${link.slug}">go.velairc.app/${link.slug}</a>${copy(link)}<small>${name(link)}</small>${link.enabled ? '' : html`<small>Retired</small>`}${link.enabled && isBroken(link) ? html`<small class="bad-text">⚠ ${trouble(link)}</small>` : ''}</td>
<td>${placeLabel(link.source) || '–'}</td><td>${link.campaign ? html`<a href="/?campaign=${encodeURIComponent(link.campaign)}">${link.campaign}</a>` : '–'}</td>
<td class="n">${number(link.period)}</td><td class="n">${number(link.total)}</td><td style="white-space:nowrap">${link.created}</td></tr>`)}</tbody></table></div>
<p class="row"><span class="soft">Ticked links:</span><button name="action" value="retire">Retire</button><button name="action" value="restore">Put Back in Use</button></p></form>` : html`<p>${filtered ? html`No links match. <a href="/">Clear Filters</a>` : html`No links yet. <a href="/new">Make the First One</a>`}</p>`}
<div class="row"><button type="button" data-script hidden data-copy="${shown.map((link) => `https://go.velairc.app/${link.slug}`).join('\n')}">Copy These Links</button><a class="button" href="/links.csv?${csv}">Download as CSV</a><form method="post" action="/check"><button>Check for Broken Links</button></form></div>
<p class="soft">Clicks are totals, so one person clicking twice counts twice. Days are in UTC.</p>`)
}

function fields(value: (name: string) => string, campaigns: string[]): { destination: Safe; about: Safe } {
  return {
    destination: html`<label>Where it goes<small>A page on velairc.app, the App Store, TestFlight or GitHub.</small><input type="url" name="destination" required list="pages" value="${value('destination')}" placeholder="https://velairc.app/"></label>
<datalist id="pages">${DESTINATIONS.map(([url, label]) => html`<option value="${url}">${label}</option>`)}</datalist>
<label>Title<small>Only you see it. It’s how you’ll find the link later.</small><input type="text" name="title" maxlength="120" value="${value('title')}"></label>
<label>Campaign<small>Links that belong together, such as 2.7-release. Google Analytics gets it too.</small><input type="text" name="campaign" maxlength="60" list="campaigns" autocapitalize="none" autocomplete="off" value="${value('campaign')}"></label>
<datalist id="campaigns">${campaigns.map((one) => html`<option value="${one}">`)}</datalist>`,
    about: html`<label>Kind of place<small>How Google Analytics groups the visits.</small><select name="medium">${MEDIUMS.map((one) => option(one.value, one.label, value('medium') || 'social'))}</select></label>
<label>Notes<small>Only you see them.</small><textarea name="notes" rows="3" maxlength="2000">${value('notes')}</textarea></label>`,
  }
}

export function newPage(campaigns: string[], form?: FormData, problem = ''): Response {
  const value = (key: string) => String(form?.get(key) ?? '')
  const { destination, about } = fields(value, campaigns)
  return page('New Link', '/new', html`<h1>New Link</h1>
${problem ? html`<p class="note bad" role="alert">${problem}</p>` : ''}
<form class="stack" id="new" method="post" action="/new">${destination}
<fieldset><legend>Where you’ll post it</legend><div class="checks">${NETWORKS.map((one) => html`<label><input type="checkbox" name="network" value="${one.source}" data-label="${one.label}" data-ending="${one.ending}"${!form || form.getAll('network').includes(one.source) ? html` checked` : ''}> ${one.label}</label>`)}</div>
<p><label>Somewhere else<input type="text" name="place" maxlength="20" autocapitalize="none" autocomplete="off" placeholder="Such as Reddit" value="${value('place')}"></label></p>
<small>Each place gets a link of its own, so you can compare them.</small></fieldset>
<label>Name<small>Leave it empty for three random letters. A name gets an ending for each place, such as hi-x.</small><input type="text" name="name" maxlength="38" autocapitalize="none" autocomplete="off" spellcheck="false" value="${value('name')}"></label>
<details${value('notes') || (value('medium') && value('medium') !== 'social') ? html` open` : ''}><summary>More Options</summary><div class="stack">${about}</div></details>
<div data-script hidden><small>You’ll get</small><div id="preview" style="white-space:pre-line;overflow-wrap:anywhere"></div></div>
<div class="row"><button class="main">Create</button><button name="random" value="1">Create Random Link</button></div></form>`, problem ? 400 : 200)
}

/** One bar a day, or a week when there are too many days to tell apart. */
function chart(days: { day: string; people: number; scans: number }[]): Safe {
  const step = days.length > 100 ? 7 : 1
  const bars: { label: string; people: number }[] = []
  for (let i = 0; i < days.length; i += step) {
    const part = days.slice(i, i + step)
    bars.push({ label: step > 1 ? `Week of ${date(part[0].day)}` : date(part[0].day), people: part.reduce((all, one) => all + one.people, 0) })
  }
  const top = Math.max(...bars.map((bar) => bar.people), 1)
  const [width, height, left, base] = [760, 200, 40, 172]
  const slot = (width - left) / bars.length
  const thick = Math.min(24, Math.max(1, slot - 2))
  const shapes = bars.map((bar, i) => {
    const x = left + i * slot + (slot - thick) / 2
    const tall = (bar.people / top) * (base - 16)
    const r = Math.min(4, thick / 2, tall)
    const path = `M${x.toFixed(1)},${base}v${(r - tall).toFixed(1)}q0,-${r} ${r},-${r}h${(thick - 2 * r).toFixed(1)}q${r},0 ${r},${r}V${base}z`
    return html`<g><title>${bar.label}: ${number(bar.people)}</title><rect class="hit" x="${(left + i * slot).toFixed(1)}" y="0" width="${slot.toFixed(1)}" height="${base}"/>${bar.people ? html`<path class="bar" d="${path}"/>` : ''}</g>`
  })
  const every = Math.ceil(bars.length / 6)
  return html`<svg class="chart" viewBox="0 0 ${width} ${height}" role="img" aria-label="Clicks for each ${step > 1 ? 'week' : 'day'}, ${top} at most. The table below has the numbers.">
<line x1="${left}" x2="${width}" y1="16" y2="16"/><line x1="${left}" x2="${width}" y1="${base}" y2="${base}"/><text x="${left - 8}" y="20" text-anchor="end">${number(top)}</text><text x="${left - 8}" y="${base + 4}" text-anchor="end">0</text>
${shapes}${bars.map((bar, i) => (i % every === 0 && left + i * slot < width - 50 ? html`<text x="${(left + i * slot).toFixed(1)}" y="${height - 8}">${bar.label.replace('Week of ', '')}</text>` : ''))}</svg>`
}

export function linkPage(link: Row, days: { day: string; people: number; scans: number }[], count: number, { told: what = null, problem = '', form }: { told?: string | null; problem?: string; form?: FormData }): Response {
  const value = (key: string) => String(form ? (form.get(key) ?? '') : (link[key as keyof Link] ?? ''))
  const { destination, about } = fields(value, [])
  const busy = days.filter((day) => day.people).reverse()
  return page(link.slug, '', html`<p><a href="/">All Links</a></p>
<h1>go.velairc.app/${link.slug}</h1>
${told(what)}${problem ? html`<p class="note bad" role="alert">The link wasn’t changed. ${problem}</p>` : ''}
${link.enabled && isBroken(link) ? html`<p class="note bad">${trouble(link)}, as of ${link.checked}. Change where the link goes below.</p>` : ''}
${link.enabled ? '' : html`<p class="note">This link is retired. People who click it land on velairc.app.</p>`}
<div class="row"><button type="button" class="main" data-script hidden data-copy="https://go.velairc.app/${link.slug}">Copy Link</button><a class="button" href="/new?from=${link.slug}">Duplicate</a><a class="button" href="${target(link)}" rel="noreferrer" target="_blank">Open Its Page</a></div>
<p class="soft">${[placeLabel(link.source), link.campaign, `Created ${link.created}`].filter(Boolean).join(' · ')}</p>
<div class="two"><div>
<form method="get" class="row" style="margin-bottom:16px"><label class="row">Clicks from <select name="days" style="width:auto">${PERIODS.map(([days, label]) => option(days, label, count))}</select></label><button>Show</button></form>
${tiles([link], count)}${chart(days)}
<details><summary>Numbers by Day</summary>${busy.length ? html`<table><thead><tr><th>Day<th class="n">Clicks<th class="n">From QR codes</tr></thead><tbody>${busy.map((day) => html`<tr><td>${day.day}</td><td class="n">${number(day.people)}</td><td class="n">${number(day.scans)}</td></tr>`)}</tbody></table>` : html`<p>No clicks in this time.</p>`}</details>
</div><aside><img class="qr" src="/qr/${link.slug}.svg" alt="QR code for go.velairc.app/${link.slug}" width="240" height="240">
<p class="row"><a class="button" href="/qr/${link.slug}.svg" download="vela-${link.slug}.svg">SVG</a><button type="button" data-script hidden data-png="${link.slug}">PNG</button></p>
<p class="soft">SVG for print, PNG for slides and videos. The code never changes, even if you change where the link goes.</p></aside></div>
<h2>Change This Link</h2>
<form class="stack" method="post">${destination}${about}<div><button class="main" name="action" value="save">Save</button></div></form>
<h2>${link.enabled ? 'Retire' : 'Put Back in Use'}</h2>
<form class="stack" method="post">${link.enabled ? html`<p>A retired link sends people to velairc.app and leaves the list. Its clicks are kept, and you can put it back.</p><div><button name="action" value="retire">Retire</button></div>` : html`<div><button name="action" value="restore">Put Back in Use</button></div>`}
${link.total + link.bots === 0 ? html`<p>Nothing has opened this link yet, so you can also delete it. Don’t if it’s already in a post.</p><div><button name="action" value="delete">Delete</button></div>` : ''}</form>`, problem ? 400 : 200)
}

export function campaignsPage(links: Row[], days: number): Response {
  const groups = new Map<string, Row[]>()
  for (const link of links) if (link.campaign) groups.set(link.campaign, [...(groups.get(link.campaign) ?? []), link])
  return page('Campaigns', '/campaigns', html`<h1>Campaigns</h1>
<form method="get" class="row"><label class="row">Clicks from <select name="days" style="width:auto">${PERIODS.map(([value, label]) => option(value, label, days))}</select></label><button>Show</button></form>
${groups.size ? '' : html`<p>No campaigns yet. Give a link a campaign and it shows up here.</p>`}
${[...groups].map(([campaign, members]) => {
  const places = new Map<string, number>()
  for (const link of members) places.set(link.source, (places.get(link.source) ?? 0) + link.period)
  const ranked = [...places].sort((a, b) => b[1] - a[1])
  const top = Math.max(...places.values(), 1)
  const total = members.reduce((all, link) => all + link.period, 0)
  return html`<h2>${campaign}</h2><table><caption>${number(total)} ${total === 1 ? 'click' : 'clicks'}, ${period(days).toLowerCase()}. <a href="/?show=all&amp;campaign=${encodeURIComponent(campaign)}">${members.length === 1 ? 'See Its Link' : `See Its ${members.length} Links`}</a></caption>
<thead><tr><th style="width:30%">Place<th class="n" style="width:80px">Clicks<th><span style="position:absolute;width:1px;height:1px;overflow:hidden">Compared</span></tr></thead>
<tbody>${ranked.map(([source, clicks]) => html`<tr><td>${placeLabel(source) || 'No place'}</td><td class="n">${number(clicks)}</td><td class="meter" aria-hidden="true">${clicks ? html`<i style="width:${Math.round((clicks / top) * 100)}%"></i>` : ''}</td></tr>`)}</tbody></table>`
})}
<h2>What People Did Next</h2>
<p>These clicks end where the page opens. For what people did on velairc.app, open Google Analytics, go to <strong>Reports → Acquisition → Traffic acquisition</strong>, and choose <strong>Session campaign</strong>. It counts only visitors who allow it, so its numbers are lower.</p>`)
}
