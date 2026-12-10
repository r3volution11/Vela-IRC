// Steps that differ between the Mac, iPhone and iPad.
//
// A page keeps one text for every device and puts only what differs in
// device blocks:
//
//   ::: device mac
//   Choose **File → Find Channels…** (<kbd>⌘J</kbd>).
//   :::
//
//   ::: device touch
//   Tap **Discover** at the top of the sidebar.
//   :::
//
// `touch` is iPhone and iPad together; `mac`, `iphone` and `ipad` can be
// combined (`::: device mac ipad`). Inline, <Device mac>⌘J</Device> and
// <Device touch>tap Discover</Device> do the same inside a sentence.
//
// The visitor's device (the head script below, or their choice in the
// switch at the top of the page) is set on <html data-device>, and CSS hides
// the blocks for other devices. With no device set (search engines, other
// computers and phones, no JavaScript) every block shows, labeled ("On the
// Mac"), so nothing is ever hidden from a page that can't tell.
//
// A page about one device says so in its frontmatter (`devices: [mac]`):
// the sidebar shows a badge, and the page a note for other devices.

import { existsSync, readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import container from 'markdown-it-container'
import type MarkdownIt from 'markdown-it'
import type { DefaultTheme } from 'vitepress'

export const DEVICES = ['mac', 'iphone', 'ipad'] as const
export type Device = (typeof DEVICES)[number]

const NAMES: Record<string, readonly Device[]> = {
  mac: ['mac'],
  iphone: ['iphone'],
  ipad: ['ipad'],
  touch: ['iphone', 'ipad'],
}

/** `mac`, `touch`, `iphone ipad`… as devices, in the site's order. Throws on a word that isn't one. */
export function parseDevices(words: readonly string[], where: string): Device[] {
  if (words.length === 0) throw new Error(`${where}: a device block needs its devices, like "::: device mac" or "::: device touch"`)
  const chosen = new Set<Device>()
  for (const word of words) {
    const devices = NAMES[word]
    if (!devices) throw new Error(`${where}: "${word}" isn't a device; use mac, iphone, ipad or touch`)
    devices.forEach((device) => chosen.add(device))
  }
  return DEVICES.filter((device) => chosen.has(device))
}

/** "the Mac", "iPhone", "iPhone and iPad", "the Mac and iPad". */
export function devicePhrase(devices: readonly Device[]): string {
  const names = devices.map((device) => ({ mac: 'the Mac', iphone: 'iPhone', ipad: 'iPad' })[device])
  return names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names.at(-1)}` : names[0]
}

/** The badge for a page about some devices: "Mac", "iPhone & iPad". */
export function deviceBadge(devices: readonly Device[]): string {
  const names = devices.map((device) => ({ mac: 'Mac', iphone: 'iPhone', ipad: 'iPad' })[device])
  return names.join(' & ')
}

const escapeHTML = (text: string) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

/** The `::: device …` container, and the switch for pages with inline <Device> only. */
export function deviceBlocks(md: MarkdownIt) {
  md.core.ruler.push('vela-device-inline', (state) => {
    if (!/<Device[\s>]/.test(state.src)) return
    const env = state.env as { frontmatter?: Record<string, unknown> }
    env.frontmatter = { ...(env.frontmatter ?? {}), deviceBlocks: true }
  })
  md.use(container, 'device', {
    validate: (params: string) => /^device(\s|$)/.test(params.trim()),
    render(tokens: { info: string; nesting: number }[], index: number, _options: unknown, env: { relativePath?: string; frontmatter?: Record<string, unknown> }) {
      const token = tokens[index]
      if (token.nesting !== 1) return '</div>\n'
      const devices = parseDevices(token.info.trim().split(/\s+/).slice(1), env.relativePath ?? 'a page')
      // The page's switch ("Showing Steps For") appears only where it changes something.
      env.frontmatter = { ...(env.frontmatter ?? {}), deviceBlocks: true }
      const label = escapeHTML(`On ${devicePhrase(devices)}`)
      return `<div class="device-only device-block" data-devices="${devices.join(' ')}"><p class="device-label">${label}</p>\n`
    },
  })
}

/**
 * Sets <html data-device> before the page paints: the visitor's own choice
 * if they made one, otherwise their device, but only when the browser says
 * plainly which: an iPhone, an iPad (iPadOS reports a Mac with touch), or a
 * Mac. Anything else gets no device and sees every block. Safe to run more
 * than once: VitePress adds head scripts again on the first navigation.
 */
export const DEVICE_HEAD_SCRIPT = `(function(){try{var h=document.documentElement;if(h.dataset.device)return;var c=null;try{c=localStorage.getItem('vela-device')}catch(e){}if(c==='mac'||c==='iphone'||c==='ipad'){h.dataset.device=c;return}var u=navigator.userAgent||'';if(/bot|crawl|spider|slurp/i.test(u))return;var t=navigator.maxTouchPoints||0;if(/iPhone|iPod/.test(u))h.dataset.device='iphone';else if(/iPad/.test(u)||(/Macintosh/.test(u)&&t>1))h.dataset.device='ipad';else if(/Macintosh/.test(u))h.dataset.device='mac'}catch(e){}})()`

const website = join(dirname(fileURLToPath(import.meta.url)), '..')

/** A page's `devices:` frontmatter (`devices: [mac]`), if it has one. */
export function pageDevices(link: string): Device[] | undefined {
  const file = join(website, `${link.replace(/^\//, '').replace(/\/$/, '/index')}.md`)
  if (!existsSync(file)) return undefined
  const frontmatter = readFileSync(file, 'utf8').match(/^---\n([\s\S]*?)\n---/)?.[1]
  const value = frontmatter?.match(/^devices:\s*\[([^\]]*)\]\s*$/m)?.[1]
  if (value === undefined) return undefined
  return parseDevices(value.split(',').map((word) => word.trim()).filter(Boolean), file)
}

/**
 * The sidebar with a badge after each page about only some devices. The
 * plain name stays the prev/next links' text, and the breadcrumbs (seo.mts)
 * only use the groups' names.
 */
export function withDeviceBadges(sidebar: DefaultTheme.SidebarItem[]): DefaultTheme.SidebarItem[] {
  return sidebar.map((item) => {
    const items = item.items ? withDeviceBadges(item.items) : undefined
    const devices = item.link ? pageDevices(item.link) : undefined
    if (!devices || !item.text) return items ? { ...item, items } : item
    return {
      ...item,
      ...(items ? { items } : {}),
      text: `${escapeHTML(item.text)} <span class="device-badge">${escapeHTML(deviceBadge(devices))}</span>`,
      docFooterText: item.text,
    }
  })
}
