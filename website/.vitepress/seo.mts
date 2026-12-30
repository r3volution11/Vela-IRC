// Per-page SEO, wired in through config.mts's transformHead.
//
// Every page gets its own canonical URL, Open Graph and Twitter tags, and a
// schema.org JSON-LD @graph: the site, its author, Vela itself (a
// SoftwareApplication with its download), the page (a TechArticle, or a
// WebPage for home) and its breadcrumbs, which follow the sidebar.
//
// scripts/check-site.mjs verifies the built site against this.

import { readdirSync, readFileSync } from 'node:fs'
import type { DefaultTheme, HeadConfig, TransformContext } from 'vitepress'

export const SITE = 'https://velairc.app'
export const REPO_URL = 'https://github.com/r3volution11/Vela-IRC'
/** The release workflow publishes a stable asset with exactly this name. */
export const DOWNLOAD_URL = `${REPO_URL}/releases/latest/download/Vela.dmg`
/** Vela IRC on the App Store: iPhone, iPad and the Mac App Store edition (theme/constants.ts). */
export const APP_STORE_URL = 'https://apps.apple.com/app/id6844703471'
/** Vela's own accounts, beside GitHub in the nav bar and in schema.org's sameAs. */
export const X_URL = 'https://x.com/VelaIRCApp'
export const MASTODON_URL = 'https://mastodon.social/@VelaIRC'
export const SUPPORT_EMAIL = 'support@velairc.app'

const SITE_NAME = 'Vela'
const TAGLINE = 'A modern IRC client for Mac, iPhone and iPad'
const SITE_DESCRIPTION =
  'Vela is a free, open-source IRC client for Mac, iPhone and iPad that you can make look and work the way you want, with inline media, IRCv3, bouncer support, iCloud sync and VS Code-style themes.'

/**
 * The newest released version in CHANGELOG.md ("## 1.0.0 - 2026-11-18",
 * "## 2.0 - 2026-12-20"), if any: a version still marked Unreleased
 * ("## 2.0 - Unreleased") isn't out yet.
 */
function latestVersion(): string | undefined {
  try {
    const changelog = readFileSync(new URL('../../CHANGELOG.md', import.meta.url), 'utf8')
    for (const [, version, rest] of changelog.matchAll(/^## \[?(\d+\.\d+(?:\.\d+)?[^\]\s]*)\]?(.*)$/gm)) {
      if (!/Unreleased/i.test(rest)) return version
    }
    return undefined
  } catch {
    return undefined
  }
}
const version = latestVersion()

/** How many themes come with Vela: the theme files in VelaTheme's BuiltInThemes. */
function builtInThemeCount(): number | undefined {
  try {
    const dir = new URL('../../Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/', import.meta.url)
    return readdirSync(dir).filter((name) => name.endsWith('.json')).length || undefined
  } catch {
    return undefined
  }
}
const themeCount = builtInThemeCount()

const ids = {
  website: `${SITE}/#website`,
  author: `${SITE}/#author`,
  app: `${SITE}/#app`,
}

/** guide/install.md → https://velairc.app/guide/install (clean URLs, as in the sitemap) */
export function pageUrl(relativePath: string): string {
  const path = relativePath.replace(/(^|\/)index\.md$/, '$1').replace(/\.md$/, '')
  return `${SITE}/${path}`
}

/** The sidebar link form of a page: /guide/install */
const sidebarPath = (relativePath: string) =>
  '/' + relativePath.replace(/(^|\/)index\.md$/, '$1').replace(/\.md$/, '')

/** Sidebar groups containing the page, each linked to its first page. */
function breadcrumbTrail(sidebar: DefaultTheme.SidebarItem[], relativePath: string) {
  const target = sidebarPath(relativePath)
  const firstLink = (item: DefaultTheme.SidebarItem): string | undefined =>
    item.link || item.items?.map(firstLink).find(Boolean)

  const walk = (items: DefaultTheme.SidebarItem[] | undefined, ancestors: { name: string; path: string }[]): typeof ancestors | null => {
    for (const item of items || []) {
      if (item.link === target) return ancestors
      if (item.items) {
        const found = walk(item.items, [...ancestors, { name: item.text ?? '', path: firstLink(item) ?? '' }])
        if (found) return found
      }
    }
    return null
  }
  return (walk(sidebar, []) || []).filter((group) => group.path && group.path !== target)
}

const has = (head: HeadConfig[], attr: string, value: string) =>
  head.some(([, attrs]) => (attrs as Record<string, string>)?.[attr] === value)

export const softwareApplication = {
  '@type': 'SoftwareApplication',
  '@id': ids.app,
  name: 'Vela',
  alternateName: 'Vela IRC',
  description: SITE_DESCRIPTION,
  url: `${SITE}/`,
  applicationCategory: 'CommunicationApplication',
  applicationSubCategory: 'IRC client',
  // macOS 26, iOS 26 and iPadOS 26 or later; the Mac app is universal
  // (Apple silicon and Intel), so there's no processor to name.
  operatingSystem: 'macOS 26, iOS 26, iPadOS 26',
  ...(version ? { softwareVersion: version } : {}),
  downloadUrl: DOWNLOAD_URL,
  installUrl: `${SITE}/guide/install`,
  releaseNotes: `${SITE}/changelog`,
  screenshot: `${SITE}/screenshots/home-night.webp`,
  image: `${SITE}/og-image.jpg`,
  license: 'https://www.mozilla.org/MPL/2.0/',
  isAccessibleForFree: true,
  offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
  author: { '@id': ids.author },
  // The source, the App Store's page (iPhone, iPad and the Mac App Store
  // edition), and Vela's accounts on X and Mastodon.
  sameAs: [REPO_URL, APP_STORE_URL, X_URL, MASTODON_URL],
  featureList: [
    'One app for Mac, iPhone and iPad: a direct download or the Mac App Store on the Mac, the App Store on iPhone and iPad',
    'iCloud sync of networks, passwords, themes and settings between your devices',
    'Every surface themable with VS Code-style color tokens',
    `${themeCount ? `${themeCount} built-in themes` : 'Built-in themes'}, a live theme editor and VS Code theme import (.json and .vsix)`,
    'Sidebar with a collapsible rail, Vivaldi-style tab stacks, or Focus with nothing but the conversation',
    'Modern, Classic IRC and Columns message styles',
    'Presets: a window layout, a message style and a density, combined freely',
    'Inline images, GIFs, link cards and YouTube, Vimeo, Twitch and Streamable players',
    'IRCv3: server-time, chathistory, reactions, replies, typing indicators and message redaction',
    'SASL PLAIN and EXTERNAL, client certificates and TLS',
    'ZNC and soju bouncer support',
    'Discover and Quick Connect: find channels across IRC and join them on a network you have not added yet',
    'Command palette, quick switcher and message search',
    'Catch Me Up and Recap with Apple Intelligence, or OpenAI, Anthropic, Google Gemini, Ollama and LM Studio',
    'Siri, Shortcuts, Spotlight, Alfred, Raycast, AppleScript and vela:// links',
    'VS Code-style settings.json with live reload',
  ],
}

export function buildPageHead({ pageData }: TransformContext, sidebar: DefaultTheme.SidebarItem[]): HeadConfig[] {
  if (pageData.isNotFound) return []

  const fm = pageData.frontmatter || {}
  const url = pageUrl(pageData.relativePath)
  const isHome = pageData.relativePath === 'index.md'
  const title = isHome ? `${SITE_NAME} — ${TAGLINE}` : String(fm.title || pageData.title || SITE_NAME)
  const socialTitle = isHome ? title : `${title} · ${SITE_NAME}`
  const description = String(pageData.description || fm.description || SITE_DESCRIPTION)
  const fmHead: HeadConfig[] = fm.head || []

  const head: HeadConfig[] = []
  if (!fmHead.some(([tag, attrs]) => tag === 'link' && (attrs as Record<string, string>)?.rel === 'canonical')) {
    head.push(['link', { rel: 'canonical', href: url }])
  }
  const meta: [string, string, string][] = [
    ['property', 'og:type', isHome ? 'website' : 'article'],
    ['property', 'og:url', url],
    ['property', 'og:title', socialTitle],
    ['property', 'og:description', description],
    ['name', 'twitter:title', socialTitle],
    ['name', 'twitter:description', description],
  ]
  for (const [attr, key, content] of meta) {
    if (!has(fmHead, attr, key)) head.push(['meta', { [attr]: key, content }])
  }

  const crumbs = breadcrumbTrail(sidebar, pageData.relativePath)
  const breadcrumb = {
    '@type': 'BreadcrumbList',
    '@id': `${url}#breadcrumb`,
    itemListElement: [
      { '@type': 'ListItem', position: 1, name: 'Home', item: `${SITE}/` },
      ...crumbs.map((crumb, i) => ({ '@type': 'ListItem', position: i + 2, name: crumb.name, item: `${SITE}${crumb.path}` })),
      ...(isHome ? [] : [{ '@type': 'ListItem', position: crumbs.length + 2, name: title }]),
    ],
  }

  const page = {
    '@type': isHome ? 'WebPage' : 'TechArticle',
    '@id': `${url}#webpage`,
    url,
    name: title,
    ...(isHome ? {} : { headline: title }),
    description,
    inLanguage: 'en',
    isPartOf: { '@id': ids.website },
    about: { '@id': ids.app },
    ...(isHome ? { mainEntity: { '@id': ids.app } } : {}),
    author: { '@id': ids.author },
    publisher: { '@id': ids.author },
    breadcrumb: { '@id': `${url}#breadcrumb` },
    ...(pageData.lastUpdated ? { dateModified: new Date(pageData.lastUpdated).toISOString() } : {}),
  }

  const graph = [
    {
      '@type': 'WebSite',
      '@id': ids.website,
      url: `${SITE}/`,
      name: SITE_NAME,
      alternateName: 'Vela IRC',
      description: SITE_DESCRIPTION,
      inLanguage: 'en',
      publisher: { '@id': ids.author },
    },
    {
      '@type': 'Person',
      '@id': ids.author,
      name: 'Doug C. Hardester',
      alternateName: 'r3volution11',
      url: 'https://github.com/r3volution11',
    },
    softwareApplication,
    page,
    breadcrumb,
  ]

  head.push(['script', { type: 'application/ld+json' }, JSON.stringify({ '@context': 'https://schema.org', '@graph': graph })])
  return head
}
