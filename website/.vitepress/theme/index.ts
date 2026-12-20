// The default VitePress theme, dressed in Vela's own palettes: Vela Night in
// dark mode and Vela Day in light mode (see vela.css). Without Inter, so text
// uses the system font, like the app.
import DefaultTheme from 'vitepress/theme-without-fonts'
import { inBrowser, type Theme } from 'vitepress'
import { h } from 'vue'
import Screenshot from './components/Screenshot.vue'
import ShowcaseRow from './components/ShowcaseRow.vue'
import LayoutShowcase from './components/LayoutShowcase.vue'
import HomeHeroShot from './components/HomeHeroShot.vue'
import HomeRequirements from './components/HomeRequirements.vue'
import NavDownload from './components/NavDownload.vue'
import DownloadCard from './components/DownloadCard.vue'
import ConsentBanner from './components/ConsentBanner.vue'
import AnalyticsSettings from './components/AnalyticsSettings.vue'
import JoinChannel from './components/JoinChannel.vue'
import Device from './components/Device.vue'
import DeviceBar from './components/DeviceBar.vue'
import DeviceVideo from './components/DeviceVideo.vue'
import HolidaySnow from './components/HolidaySnow.vue'
import HolidayHat from './components/HolidayHat.vue'
import HolidayHeroImage from './components/HolidayHeroImage.vue'
import { initAnalytics } from './analytics'
import { installDeviceState } from './deviceState'
import './vela.css'

export default {
  extends: DefaultTheme,
  Layout() {
    return h(DefaultTheme.Layout, null, {
      // December's snow and Santa hat (holidays.ts); nothing on other dates.
      'home-hero-before': () => h(HolidaySnow),
      'nav-bar-title-before': () => h(HolidayHat),
      'home-hero-image': () => h(HolidayHeroImage),
      'home-hero-actions-after': () => h(HomeRequirements),
      'home-hero-after': () => h(HomeHeroShot),
      'nav-bar-content-after': () => h(NavDownload),
      // Showing Steps For, above a page's title (devices.mts). Never in the
      // nav bar or its phone-width menu, which stay free for a language menu.
      'doc-before': () => h(DeviceBar),
      'layout-bottom': () => h(ConsentBanner),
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
