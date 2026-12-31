import { defineConfig, type DefaultTheme } from 'vitepress'
import { buildPageHead, MASTODON_URL, REPO_URL, SITE, SUPPORT_EMAIL, X_URL } from './seo.mts'
import { repoLinks } from './repoLinks.mts'
import { readFileSync } from 'node:fs'
import { checkPageDevices, DEVICE_HEAD_SCRIPT, deviceBlocks, pageDeviceHead, withDeviceBadges } from './devices.mts'
import { checkPageCovers } from '../scripts/features.mjs'

// The ?bg= proposal's script (vela.css, after Vela Night's colours).
const BG_PROPOSAL_SCRIPT = `(() => { try { const asked = new URLSearchParams(location.search).get('bg'); if (asked) sessionStorage.setItem('vela-bg', asked); const bg = sessionStorage.getItem('vela-bg'); if (bg === 'deeper' || bg === 'scene') document.documentElement.dataset.velaBg = bg; } catch {} })()`

// One sidebar for the whole site, grouped by what a page is for. seo.mts
// walks it for each page's breadcrumbs and takes the first entry that links
// a page, so list each page once (Keyboard shortcuts lives in Reference).
const sidebar: DefaultTheme.SidebarItem[] = [
  {
    text: 'Getting Started',
    items: [
      { text: 'Install', link: '/guide/install' },
      { text: 'Updates', link: '/guide/updates' },
      { text: 'Beta Versions', link: '/guide/beta' },
      { text: 'First Launch', link: '/guide/first-launch' },
      { text: 'Adding a Network', link: '/guide/adding-a-network' },
      { text: 'Connecting Through a Bouncer', link: '/guide/bouncers' },
      { text: 'Finding Channels', link: '/guide/finding-channels' },
      { text: 'Joining Channels', link: '/guide/joining-channels' },
      { text: 'iCloud Sync', link: '/guide/icloud-sync' },
    ],
  },
  {
    text: 'Using Vela',
    items: [
      { text: 'The Window', link: '/guide/the-window' },
      { text: 'Getting Around', link: '/guide/getting-around' },
      { text: 'Accessibility', link: '/guide/accessibility' },
      { text: 'Messages & Layouts', link: '/guide/messages-and-layouts' },
      { text: 'Presets', link: '/guide/presets' },
      { text: 'Window Sizes', link: '/guide/window-sizes' },
      { text: 'Tab Stacks', link: '/guide/tab-stacks' },
      { text: 'Tiles', link: '/guide/tiles' },
      { text: 'Sending Messages', link: '/guide/sending-messages' },
      { text: 'Emoji & GIFs', link: '/guide/emoji-and-gifs' },
      { text: 'Search or Commands', link: '/guide/command-palette' },
      { text: 'Inline Media & Privacy', link: '/guide/inline-media' },
      { text: 'Reactions, Replies & Typing', link: '/guide/reactions-replies-typing' },
      { text: 'Notifications & Highlights', link: '/guide/notifications' },
      { text: 'Activity', link: '/guide/activity' },
      { text: 'Member List', link: '/guide/member-list' },
      { text: 'User Menu & Moderation', link: '/guide/user-menu' },
      { text: 'Report, Ignore & Hide', link: '/guide/report-and-hide' },
      { text: 'Chat Logs', link: '/guide/chat-logs' },
      { text: 'Apple Intelligence & Translation', link: '/guide/apple-intelligence' },
      { text: 'AI Providers', link: '/guide/ai-models' },
      { text: 'AI Privacy', link: '/guide/ai-privacy' },
      { text: 'Recap', link: '/guide/recap' },
      { text: 'Integrations', link: '/guide/integrations' },
      { text: 'Siri, Shortcuts & Spotlight', link: '/guide/siri-shortcuts' },
      { text: 'Links & AppleScript', link: '/guide/automation' },
      { text: 'Alfred & Raycast', link: '/guide/alfred-and-raycast' },
    ],
  },
  {
    text: 'Customization',
    items: [
      { text: 'Choosing a Theme', link: '/customize/themes' },
      { text: 'Theme Editor', link: '/customize/theme-editor' },
      { text: 'Importing VS Code Themes', link: '/customize/vs-code-themes' },
      { text: 'Creating Themes', link: '/customize/creating-themes' },
      { text: 'App Icon', link: '/customize/app-icon' },
      { text: 'Settings Editor', link: '/customize/settings-editor' },
      { text: 'settings.json', link: '/customize/settings-json' },
    ],
  },
  {
    text: 'Reference',
    items: [
      { text: 'Keyboard Shortcuts', link: '/reference/keyboard-shortcuts' },
      { text: 'Slash Commands', link: '/reference/slash-commands' },
      { text: 'Settings Keys', link: '/reference/settings' },
      { text: 'Theme Tokens', link: '/reference/theme-tokens' },
      { text: 'Built-In Themes', link: '/reference/built-in-themes' },
      { text: 'IRCv3 Support', link: '/reference/ircv3' },
      { text: 'Supported Media Sites', link: '/reference/media-sites' },
    ],
  },
  {
    text: 'Help',
    items: [
      { text: 'Support', link: '/support' },
      { text: 'Troubleshooting & FAQ', link: '/help/troubleshooting' },
      { text: 'Privacy', link: '/help/privacy' },
      { text: 'Community Terms', link: '/terms' },
      { text: 'Changelog', link: '/changelog' },
      { text: 'License & Credits', link: '/help/license' },
      { text: 'About Vela', link: '/about' },
    ],
  },
]

/** A theme from the Vela Theme for VS Code, for Shiki. */
function codeTheme(id: string) {
  return JSON.parse(readFileSync(new URL(`./code-themes/${id}.json`, import.meta.url), 'utf8'))
}

export default defineConfig({
  lang: 'en-US',
  // Appended to every page title ("Presets | Vela — IRC client for Mac,
  // iPhone and iPad"), so page titles never repeat the name themselves.
  title: 'Vela — IRC client for Mac, iPhone and iPad',
  description: 'Vela is a free, open-source IRC client for Mac, iPhone and iPad that you can make look and work the way you want, with inline media, IRCv3, bouncer support, iCloud sync and VS Code-style themes.',
  cleanUrls: true,
  lastUpdated: true,

  // Reference partials come from the app's sources (scripts/generate.mjs);
  // they're included into pages, not pages themselves. README.md and
  // AGENTS.md are notes for people and agents working on the site.
  srcExclude: ['_generated/**', 'scripts/**', 'README.md', 'AGENTS.md'],

  sitemap: {
    hostname: SITE,
  },

  markdown: {
    // Code in Vela Day and Vela Night: the Vela Theme for VS Code
    // (github.com/r3volution11/vela-vscode-theme), copied into code-themes/.
    theme: { light: codeTheme('vela-day'), dark: codeTheme('vela-night') },
    image: { lazyLoading: true },
    config: (md) => md.use(repoLinks).use(deviceBlocks),
    // <Device mac>…</Device> works anywhere in a sentence, even first on a line.
    component: { inlineTags: ['Device'] },
  },

  // Canonical URL, social tags and schema.org data for every page (seo.mts),
  // and for a page about some devices, which device it shows (devices.mts).
  transformHead: (context) => [...buildPageHead(context, sidebar), ...pageDeviceHead(context.pageData)],

  // A misspelled device in a page's `devices:` or `alternatives:`, or a
  // `covers:` id that isn't a feature (scripts/features.mjs), fails the build.
  transformPageData: (pageData) => {
    checkPageDevices(pageData)
    checkPageCovers(pageData.frontmatter, pageData.relativePath)
  },

  head: [
    // Which device's steps to show, set before the page paints (devices.mts).
    ['script', {}, DEVICE_HEAD_SCRIPT],
    // A proposal, until Doug C. Hardester picks (#271): ?bg=deeper or
    // ?bg=scene tries a darker page in dark mode, and ?bg=current goes back.
    // It's kept for the visit (sessionStorage), so the site's links keep it.
    ['script', {}, BG_PROPOSAL_SCRIPT],
    // The favicon is Glint's V and star with no tile (scripts/export-icon.sh).
    // The SVG switches between deep blue and cyan with the browser's light or
    // dark mode, so it comes first; the PNGs and ICO are one mid blue for
    // browsers without SVG favicons. Each fallback states its sizes: without
    // them, Chrome can pick the ICO over the SVG. The touch icon is the tile.
    // Mastodon shows velairc.app as verified on @VelaIRC's profile when the
    // site links back to it with rel="me" (the nav's icons can't carry it).
    ['link', { rel: 'me', href: MASTODON_URL }],
    ['link', { rel: 'icon', type: 'image/svg+xml', href: '/favicon.svg' }],
    ['link', { rel: 'icon', type: 'image/png', sizes: '32x32', href: '/favicon-32x32.png' }],
    ['link', { rel: 'icon', type: 'image/png', sizes: '16x16', href: '/favicon-16x16.png' }],
    ['link', { rel: 'icon', type: 'image/x-icon', sizes: '16x16 32x32 48x48', href: '/favicon.ico' }],
    ['link', { rel: 'apple-touch-icon', sizes: '180x180', href: '/apple-touch-icon.png' }],
    ['meta', { name: 'theme-color', media: '(prefers-color-scheme: dark)', content: '#292D3E' }],
    ['meta', { name: 'theme-color', media: '(prefers-color-scheme: light)', content: '#FAFAFA' }],
    ['meta', { name: 'author', content: 'Doug C. Hardester' }],
    ['meta', { property: 'og:site_name', content: 'Vela' }],
    ['meta', { property: 'og:locale', content: 'en_US' }],
    ['meta', { property: 'og:image', content: `${SITE}/og-image.jpg` }],
    ['meta', { property: 'og:image:type', content: 'image/jpeg' }],
    ['meta', { property: 'og:image:width', content: '1200' }],
    ['meta', { property: 'og:image:height', content: '630' }],
    ['meta', { property: 'og:image:alt', content: 'Vela, a modern IRC client for Mac, iPhone and iPad, shown on a Mac in the Vela Night theme' }],
    ['meta', { name: 'twitter:card', content: 'summary_large_image' }],
    ['meta', { name: 'twitter:image', content: `${SITE}/og-image.jpg` }],
    ['meta', { name: 'twitter:image:alt', content: 'Vela, a modern IRC client for Mac, iPhone and iPad, shown on a Mac in the Vela Night theme' }],
  ],

  themeConfig: {
    logo: { src: '/logo.png', alt: '', width: 24, height: 24 },
    siteTitle: 'Vela',

    nav: [
      { text: 'Guide', link: '/guide/install', activeMatch: '^/guide/' },
      { text: 'Customize', link: '/customize/themes', activeMatch: '^/customize/' },
      { text: 'Reference', link: '/reference/keyboard-shortcuts', activeMatch: '^/reference/' },
      { text: 'Help', link: '/help/troubleshooting', activeMatch: '^/(help/|support|terms)' },
      { text: 'Changelog', link: '/changelog' },
      { text: 'About', link: '/about' },
    ],

    // Pages about only some devices get a tag (their `devices:` frontmatter),
    // and are dimmed for visitors on the others (devices.mts).
    sidebar: withDeviceBadges(sidebar),

    outline: { level: [2, 3] },

    // As on hardester.me: GitHub, X, Mastodon, then email. VitePress bundles
    // the simple-icons it names, so the bar loads nothing from elsewhere.
    socialLinks: [
      { icon: 'github', link: REPO_URL, ariaLabel: 'Vela on GitHub' },
      { icon: 'x', link: X_URL, ariaLabel: 'Vela on X' },
      { icon: 'mastodon', link: MASTODON_URL, ariaLabel: 'Vela on Mastodon' },
      {
        icon: { svg: '<svg role="img" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path fill-rule="evenodd" d="M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm0 2.4v2.2l8 5.2 8-5.2V6.4l-8 5.2z"/></svg>' },
        link: `mailto:${SUPPORT_EMAIL}`,
        ariaLabel: `Email ${SUPPORT_EMAIL}`,
      },
    ],

    search: { provider: 'local' },

    editLink: {
      pattern: `${REPO_URL}/edit/main/website/:path`,
      text: 'Suggest a change to this page',
    },

    lastUpdated: {
      text: 'Updated',
      formatOptions: { dateStyle: 'medium' },
    },

    footer: {
      message: `Free and open source under the <a href="/help/license">Mozilla Public License 2.0</a>. <a href="/guide/install">Download Vela</a>. <a href="/help/privacy#this-website">Privacy</a>. <a href="/terms">Community Terms</a>. Questions? See <a href="/support">Support</a>.`,
      copyright: `Copyright © ${new Date().getFullYear()} Doug C. Hardester`,
    },

    externalLinkIcon: true,
  },
})
