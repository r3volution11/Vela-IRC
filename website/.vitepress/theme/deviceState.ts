// The visitor's device and the device each page shows, in the browser
// (the rules are in deviceRules.ts).
//
// The head scripts (devices.mts) set <html data-device> and <html
// data-showing> before the first page paints. From then on this keeps them
// right: when the visitor chooses a device in Showing Steps For, and on
// every page VitePress opens without reloading, before it renders, so a
// page never paints with another page's device. The choice is kept in this
// browser only (localStorage `vela-device`), never sent anywhere.
import { ref, watch } from 'vue'
import type { Router } from 'vitepress'
import { deviceFromSearch, isDevice, pageCoverage, shownDevice, withoutDeviceParam, type Device } from './deviceRules'

const STORAGE_KEY = 'vela-device'

/** The visitor's device: chosen, from a link, or detected; null when not known. */
export const visitorDevice = ref<Device | null>(null)
/** The device the current page shows: the visitor's, or the page's first when it doesn't cover theirs. */
export const showingDevice = ref<Device | null>(null)

let covered: readonly Device[] = ['mac', 'iphone', 'ipad']

function apply() {
  const root = document.documentElement
  const showing = shownDevice(visitorDevice.value, covered)
  showingDevice.value = showing
  if (visitorDevice.value) root.dataset.device = visitorDevice.value
  else delete root.dataset.device
  if (showing) root.dataset.showing = showing
  else delete root.dataset.showing
}

/** The visitor chooses a device: every page shows it from now on, where it can. */
export function chooseDevice(device: Device) {
  try {
    localStorage.setItem(STORAGE_KEY, device)
  } catch {
    // Private browsing or blocked storage: the choice lasts until the page reloads.
  }
  visitorDevice.value = device
  apply()
}

/** A link within the site that carries `?device=`: choose it and take it out of the address. */
function takeDeviceFromAddress() {
  const device = deviceFromSearch(location.search)
  if (device === undefined) return
  if (device) chooseDevice(device)
  history.replaceState(history.state, '', withoutDeviceParam(location.pathname, location.search, location.hash))
}

/** Starts following the visitor's device and each page's devices (theme/index.ts, in the browser only). */
export function installDeviceState(router: Router) {
  const set = document.documentElement.dataset.device
  visitorDevice.value = isDevice(set) ? set : null
  // `sync`: as soon as VitePress swaps in the next page's data, before the
  // page renders, so the new page's first paint already shows the right device.
  watch(
    () => router.route.data,
    (page) => {
      takeDeviceFromAddress()
      try {
        covered = pageCoverage(page?.frontmatter, page?.relativePath).devices
      } catch {
        covered = ['mac', 'iphone', 'ipad']
      }
      apply()
    },
    { immediate: true, flush: 'sync' },
  )
  // Another tab chose a device: follow it here too.
  window.addEventListener('storage', (event) => {
    if (event.key === STORAGE_KEY && isDevice(event.newValue)) {
      visitorDevice.value = event.newValue
      apply()
    }
  })
}
