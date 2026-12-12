// Steps that differ between the Mac, iPhone and iPad: the build's half
// (the rules are in theme/deviceRules.ts, the switch and notes in
// theme/components/DeviceBar.vue).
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
// <Screenshot> and <DeviceVideo> show each device its own picture or clip.
//
// The head scripts below set <html data-device> (the visitor's device) and
// <html data-showing> (the device whose steps the page shows) before the
// page paints, and CSS hides what's for other devices. With no device known
// (search engines, other computers and phones, no JavaScript) every block
// shows, labeled ("On the Mac"), so nothing is ever hidden from a page that
// can't tell.
//
// A page about some devices says so in its frontmatter (`devices: [mac]`,
// with `alternatives` for the others): the sidebar tags it, and dims it for
// visitors on other devices, who get a note on the page.

import { existsSync, readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import container from 'markdown-it-container'
import type MarkdownIt from 'markdown-it'
import type { DefaultTheme, HeadConfig, PageData } from 'vitepress'
import { DEVICES, deviceBadge, deviceLabel, pageCoverage, parseDevices, type Device } from './theme/deviceRules.ts'

export { DEVICES, deviceBadge, parseDevices, type Device }

const escapeHTML = (text: string) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

type Env = { relativePath?: string; frontmatter?: Record<string, unknown> }

/** Marks a page as having something that changes with the device, so it shows Showing Steps For. */
const markDeviceContent = (env: Env) => {
  env.frontmatter = { ...(env.frontmatter ?? {}), deviceContent: true }
}

/**
 * The `::: device …` container. Any page with a block, a <Device> word, a
 * <Screenshot> or a <DeviceVideo> gets Showing Steps For (DeviceBar.vue).
 */
export function deviceBlocks(md: MarkdownIt) {
  md.core.ruler.push('vela-device-content', (state) => {
    if (/<(Device|DeviceVideo)[\s>/]|<Screenshot\s/.test(state.src)) markDeviceContent(state.env as Env)
  })
  // A <Screenshot> or <DeviceVideo> inside a device block is of that block's
  // devices: it gets their `devices` (unless it says otherwise), so a Mac
  // block's screenshot isn't looked for, or shown, on iPhone and iPad.
  md.core.ruler.push('vela-device-media', (state) => {
    const env = state.env as Env
    const stack: Device[][] = []
    const tag = (content: string) =>
      content.replace(/<(Screenshot|DeviceVideo)\b(?![^>]*\sdevices=)/g, `<$1 devices="${stack.at(-1)!.join(' ')}"`)
    for (const token of state.tokens) {
      if (token.type === 'container_device_open') {
        stack.push(parseDevices(token.info.trim().split(/\s+/).slice(1), `${env.relativePath ?? 'a page'} (::: device)`))
      } else if (token.type === 'container_device_close') {
        stack.pop()
      } else if (stack.length && (token.type === 'html_block' || token.type === 'html_inline')) {
        // VitePress makes a component on its own line a top-level html_inline.
        token.content = tag(token.content)
      } else if (stack.length && token.type === 'inline') {
        for (const child of token.children ?? []) if (child.type === 'html_inline') child.content = tag(child.content)
      }
    }
  })
  // Vue drops a space-only text at either end of a component's content, so
  // `itself.<Device touch> **Back** there` would read "itself.Back there".
  // Such a space moves outside the tag, where it stays; next to another
  // space, the browser shows one.
  md.core.ruler.push('vela-device-spaces', (state) => {
    for (const token of state.tokens) {
      const children = token.type === 'inline' ? token.children : null
      if (!children) continue
      for (let i = 0; i + 1 < children.length; i++) {
        const [a, b] = [children[i], children[i + 1]]
        const opens = a.type === 'html_inline' && /^<Device\b[^>]*>$/.test(a.content)
        const closes = b.type === 'html_inline' && /^<\/Device>$/.test(b.content)
        const spaceAfter = b.type === 'text' && /^\s+$/.test(b.content) && children[i + 2]?.type !== 'text'
        const spaceBefore = a.type === 'text' && /^\s+$/.test(a.content) && children[i - 1]?.type !== 'text'
        if ((opens && spaceAfter) || (closes && spaceBefore)) [children[i], children[i + 1]] = [b, a]
      }
    }
  })
  md.use(container, 'device', {
    validate: (params: string) => /^device(\s|$)/.test(params.trim()),
    render(tokens: { info: string; nesting: number }[], index: number, _options: unknown, env: Env) {
      const token = tokens[index]
      if (token.nesting !== 1) return '</div>\n'
      const words = token.info.trim().split(/\s+/).slice(1)
      const where = `${env.relativePath ?? 'a page'} (::: device)`
      if (words.length === 0) throw new Error(`${where}: a device block needs its devices, like "::: device mac" or "::: device touch"`)
      const devices = parseDevices(words, where)
      markDeviceContent(env)
      const label = escapeHTML(deviceLabel(devices))
      return `<div class="device-only device-block" data-devices="${devices.join(' ')}"><p class="device-label">${label}</p>\n`
    },
  })
}

/**
 * Sets <html data-device> and <html data-showing> before the page paints:
 *
 * 1. A link's `?device=mac|iphone|ipad`, which is also remembered, then
 *    taken out of the address (so a reload or a copied link doesn't keep
 *    choosing it after the visitor picks another).
 * 2. Otherwise the visitor's own choice, kept in this browser
 *    (localStorage `vela-device`).
 * 3. Otherwise their device, but only when the browser says plainly which:
 *    an iPhone, an iPad (iPadOS reports a Mac with touch), or a Mac.
 *    Anything else, search engines included, gets no device and sees
 *    every block.
 *
 * `data-showing` starts as the same device; a page that doesn't cover it
 * changes it with its own script (pageDeviceHead). Safe to run more than
 * once: VitePress can add head scripts again on the first navigation.
 */
export const DEVICE_HEAD_SCRIPT = `(function(){try{var h=document.documentElement,D=['mac','iphone','ipad'],c=null;try{var q=new URLSearchParams(location.search),v=q.get('device');if(v!==null){v=v.trim().toLowerCase();if(D.indexOf(v)>=0){c=v;try{localStorage.setItem('vela-device',v)}catch(e){}}q.delete('device');var s=q.toString();history.replaceState(history.state,'',location.pathname+(s?'?'+s:'')+location.hash)}}catch(e){}if(!c&&h.dataset.device)return;if(!c){try{c=localStorage.getItem('vela-device')}catch(e){}if(D.indexOf(c)<0)c=null}if(!c){var u=navigator.userAgent||'';if(/bot|crawl|spider|slurp|lighthouse/i.test(u))return;var t=navigator.maxTouchPoints||0;if(/iPhone|iPod/.test(u))c='iphone';else if(/iPad/.test(u)||(/Macintosh/.test(u)&&t>1))c='ipad';else if(/Macintosh/.test(u))c='mac'}if(c){h.dataset.device=c;h.dataset.showing=c}}catch(e){}})()`

/**
 * For a page that covers only some devices, a head script that runs after
 * DEVICE_HEAD_SCRIPT and shows the page's first device to a visitor on one
 * it doesn't cover (with the note at the top saying so). The theme does the
 * same on later pages (theme/deviceState.ts); this is for the first one,
 * before anything paints.
 */
export function pageDeviceHead(pageData: PageData): HeadConfig[] {
  if (pageData.isNotFound) return []
  const { devices, missing } = pageCoverage(pageData.frontmatter, pageData.relativePath)
  if (missing.length === 0) return []
  return [['script', {}, `(function(d){var h=document.documentElement,c=h.dataset.device;if(c&&d.indexOf(c)<0)h.dataset.showing=d[0]})(${JSON.stringify(devices)})`]]
}

/**
 * Checks a page's `devices`, `alternatives` and `alternative` as the build
 * reads it, so a misspelled device fails the build. docs:check checks that
 * the alternatives' pages exist.
 */
export function checkPageDevices(pageData: PageData) {
  pageCoverage(pageData.frontmatter, pageData.relativePath)
}

const website = join(dirname(fileURLToPath(import.meta.url)), '..')

/** A page's frontmatter `devices:` (`devices: [mac]`), if it has one. */
export function pageDevices(link: string): Device[] | undefined {
  const file = join(website, `${link.replace(/^\//, '').replace(/\/$/, '/index')}.md`)
  if (!existsSync(file)) return undefined
  const frontmatter = readFileSync(file, 'utf8').match(/^---\r?\n([\s\S]*?)\r?\n---/)?.[1]
  const value = frontmatter?.match(/^devices:\s*\[([^\]]*)\]\s*$/m)?.[1] ?? frontmatter?.match(/^devices:\s*([a-z][a-z ,]*?)\s*$/m)?.[1]
  if (value === undefined) return undefined
  return parseDevices(value.split(/[\s,]+/).filter(Boolean), `${file} (devices)`)
}

/**
 * The sidebar with a tag after each page about only some devices ("Mac",
 * "iPhone & iPad"). Its `data-devices` lets CSS dim it, still in place and
 * still a link, while the visitor's device is one it doesn't cover. The
 * plain name stays the prev/next links' text, and the breadcrumbs
 * (seo.mts) only use the groups' names.
 */
export function withDeviceBadges(sidebar: DefaultTheme.SidebarItem[]): DefaultTheme.SidebarItem[] {
  return sidebar.map((item) => {
    const items = item.items ? withDeviceBadges(item.items) : undefined
    const devices = item.link ? pageDevices(item.link) : undefined
    if (!devices || devices.length === DEVICES.length || !item.text) return items ? { ...item, items } : item
    return {
      ...item,
      ...(items ? { items } : {}),
      text: `<span class="sidebar-devices" data-devices="${devices.join(' ')}">${escapeHTML(item.text)} <span class="device-badge">${escapeHTML(deviceBadge(devices))}</span></span>`,
      docFooterText: item.text,
    }
  })
}
