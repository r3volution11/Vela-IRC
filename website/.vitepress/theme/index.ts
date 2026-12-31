// The default VitePress theme, dressed in Vela's own palettes: Vela Night in
// dark mode and Vela Day in light mode (see vela.css). Without VitePress's
// Inter, so text uses the system font, like the app; only the home page's
// hero is set in Inter, as the intro and the App Store pictures are
// (vela.css, Home Hero).
import DefaultTheme from 'vitepress/theme-without-fonts'
import { inBrowser, type Theme } from 'vitepress'
import { h } from 'vue'
import Screenshot from './components/Screenshot.vue'
import ShowcaseRow from './components/ShowcaseRow.vue'
import LayoutShowcase from './components/LayoutShowcase.vue'
import HomeHero from './components/HomeHero.vue'
import NavDownload from './components/NavDownload.vue'
import DownloadCard from './components/DownloadCard.vue'
import ConsentBanner from './components/ConsentBanner.vue'
import AnalyticsSettings from './components/AnalyticsSettings.vue'
import JoinChannel from './components/JoinChannel.vue'
import Device from './components/Device.vue'
import DeviceBar from './components/DeviceBar.vue'
import DeviceVideo from './components/DeviceVideo.vue'
import HolidayHat from './components/HolidayHat.vue'
import ZoomLinks from './components/ZoomLinks.vue'
import { initAnalytics } from './analytics'
import { installDeviceState } from './deviceState'
import './vela.css'

export default {
  extends: DefaultTheme,
  Layout() {
    return h(DefaultTheme.Layout, null, {
      // The home page's hero, in place of VitePress's own (index.md has no
      // `hero`), with December's snow in it (holidays.ts).
      'home-hero-before': () => h(HomeHero),
      // December's Santa hat on the nav bar's icon; nothing on other dates.
      'nav-bar-title-before': () => h(HolidayHat),
      'nav-bar-content-after': () => h(NavDownload),
      // Showing Steps For, above a page's title (devices.mts). Never in the
      // nav bar or its phone-width menu, which stay free for a language menu.
      'doc-before': () => h(DeviceBar),
      // The cookie banner, and the lightbox for pictures written as links
      // (the built-in themes'), which opens them large.
      'layout-bottom': () => [h(ConsentBanner), h(ZoomLinks)],
    })
  },
  enhanceApp({ app, router }) {
    // Usable in any page
    app.component('Screenshot', Screenshot)
    app.component('ShowcaseRow', ShowcaseRow)
    app.component('LayoutShowcase', LayoutShowcase)
    app.component('DownloadCard', DownloadCard)
    app.component('AnalyticsSettings', AnalyticsSettings)
    app.component('JoinChannel', JoinChannel)
    app.component('Device', Device)
    app.component('DeviceVideo', DeviceVideo)

    // The visitor's device and the one each page shows (deviceState.ts).
    if (inBrowser) installDeviceState(router)

    // The website's analytics (never the app's: it has none). Loads only on
    // velairc.app, and only once allowed; see analytics.ts.
    if (inBrowser) initAnalytics(router)
  },
} satisfies Theme
