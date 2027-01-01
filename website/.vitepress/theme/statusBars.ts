// The status bar on the iPhone's and iPad's screenshots, so a picture's
// expand badge (ZoomTrigger.vue) sits just below it, clear of the clock and
// the battery, rather than over them in the corner.
//
// One line per screen the screenshot scripts take (screenshots-ios.sh): its
// device, its shape (height over width, in points, so any scale matches) and
// its status bar's height in points. A picture of another shape gets no
// line, and its badge stays in the corner: a new Simulator, or an iPad held
// upright, needs its line here, checked against its pictures
// (scripts/lightbox.test.ts fails until it has one).

export type StatusBarScreen = { device: 'iphone' | 'ipad'; name: string; width: number; height: number; statusBar: number }

export const STATUS_BAR_SCREENS: StatusBarScreen[] = [
  { device: 'iphone', name: 'iPhone 17 Pro, upright', width: 402, height: 874, statusBar: 62 },
  { device: 'ipad', name: 'iPad Pro 13-inch, landscape', width: 1376, height: 1032, statusBar: 24 },
]

/** The screen a picture of this device and pixel size shows, within 1% of its shape. */
export function statusBarScreen(device: string, size: { width: number; height: number } | undefined): StatusBarScreen | undefined {
  if (!size || !size.width || !size.height) return undefined
  const shape = size.height / size.width
  return STATUS_BAR_SCREENS.find((screen) => screen.device === device && Math.abs(shape / (screen.height / screen.width) - 1) < 0.01)
}

/** The status bar's share of the picture's height (0 to 1), or undefined for a screen with no line. */
export function statusBarShare(device: string, size: { width: number; height: number } | undefined): number | undefined {
  const screen = statusBarScreen(device, size)
  return screen && screen.statusBar / screen.height
}
