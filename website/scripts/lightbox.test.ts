// Checks where the lightbox's expand badge sits on the iPhone's and iPad's
// screenshots (theme/statusBars.ts): every one of them is a screen with a
// known status bar, so the badge goes just below it, clear of the clock and
// the battery. A new Simulator, or an iPad held upright, fails here until it
// has its line.
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { STATUS_BAR_SCREENS, statusBarScreen, statusBarShare } from '../.vitepress/theme/statusBars.ts'
import { imageSize } from './media.mjs'

// Each picture's size, read from the files themselves as generate.mjs
// reads them: npm test runs before the build, so _generated/ may not be there.
const ios = fileURLToPath(new URL('../public/screenshots/ios/', import.meta.url))
const sizes: Record<string, { width: number; height: number }> = Object.fromEntries(
  readdirSync(ios)
    .filter((file) => /\.(webp|png)$/.test(file))
    .map((file) => [`screenshots/ios/${file}`, imageSize(readFileSync(ios + file))]),
)

test('every iPhone and iPad screenshot is a screen with a known status bar', () => {
  const shots = Object.entries(sizes).filter(([path]) => /^screenshots\/ios\/(iphone|ipad)-/.test(path))
  assert.ok(shots.length > 100, `only ${shots.length} iPhone and iPad screenshots found`)
  const unknown = shots
    .filter(([path, size]) => !statusBarScreen(path.match(/ios\/(iphone|ipad)-/)![1], size))
    .map(([path, size]) => `${path} (${size.width}×${size.height})`)
  assert.deepEqual(unknown, [], 'add these screens to STATUS_BAR_SCREENS in statusBars.ts')
})

test("the status bar's share of each screen", () => {
  assert.equal(statusBarShare('iphone', { width: 1170, height: 2543 })?.toFixed(4), (62 / 874).toFixed(4))
  assert.equal(statusBarShare('iphone', { width: 1206, height: 2622 })?.toFixed(4), (62 / 874).toFixed(4))
  assert.equal(statusBarShare('ipad', { width: 1640, height: 1230 })?.toFixed(4), (24 / 1032).toFixed(4))
})

test('other pictures keep the corner', () => {
  assert.equal(statusBarShare('mac', { width: 1400, height: 910 }), undefined)
  assert.equal(statusBarShare('iphone', { width: 1640, height: 1230 }), undefined)
  assert.equal(statusBarShare('ipad', { width: 1170, height: 2543 }), undefined)
  // No iPad picture is upright yet, so it has no line: its badge keeps the corner.
  assert.equal(statusBarShare('ipad', { width: 1230, height: 1640 }), undefined)
  assert.equal(statusBarShare('iphone', undefined), undefined)
  assert.equal(statusBarShare('iphone', { width: 0, height: 0 }), undefined)
})

test('each screen is its own shape', () => {
  for (const a of STATUS_BAR_SCREENS) {
    for (const b of STATUS_BAR_SCREENS) {
      if (a === b || a.device !== b.device) continue
      assert.ok(Math.abs(a.height / a.width / (b.height / b.width) - 1) >= 0.01, `${a.name} and ${b.name} are too alike to tell apart`)
    }
  }
})
