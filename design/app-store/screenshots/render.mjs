// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Lays out, checks and renders Vela's App Store screenshots in headless
// Chrome, at each device's exact pixel size (device scale factor 1), from
// frames.mjs and template.html. render.sh runs it; on its own:
//
//   node render.mjs layout <captures dir> [device…]
//       Measures every caption's band and writes <captures dir>/layout.json:
//       each device's band height (its tallest caption's, so a device's
//       bands match) and its screen's height below the band. The Mac's
//       window is captured to that height.
//   node render.mjs captures <device> <layout.json>
//       Lists the device's captures for render.sh, one per line, as shell
//       words: <file> <kind> <theme> <size> <content size> <test> [demo
//       arguments…] ("-" where a field doesn't apply).
//   node render.mjs render <captures dir> <out dir> <review dir> [device…]
//       Renders each device's frames to <out dir>/<device>/01.png…, checks
//       each one, and writes a contact sheet per device and a 1:1 crop of
//       each frame's band to <review dir>.
//
// A frame fails, and nothing is saved for it, when its caption runs past
// its band or over the screen, a line is clipped, a capture is scaled or
// leaves a gap, the caption isn't in the system font (SF Pro), or the
// caption's contrast with its band is under 3:1 for the title or 4.5:1
// for the line. Exits 1 if any frame failed; 2 for a usage error.
//
// Needs Google Chrome in /Applications (or VELA_CHROME) and Node 22 or
// later. Chrome runs headless: nothing shows, nothing takes the focus.

import { spawn } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { devices, frames } from './frames.mjs'

const here = path.dirname(fileURLToPath(import.meta.url))
const template = pathToFileURL(path.join(here, 'template.html')).href
const chromePath = process.env.VELA_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'

const pad = (n) => String(n).padStart(2, '0')
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

function usage(message) {
  if (message) console.error(message)
  console.error('usage: node render.mjs layout <captures dir> [device…]\n' +
    '       node render.mjs captures <device> <layout.json>\n' +
    '       node render.mjs render <captures dir> <out dir> <review dir> [device…]')
  process.exit(2)
}

function pickDevices(names) {
  for (const name of names) if (!devices[name]) usage(`No device called ${name} (mac, iphone or ipad).`)
  return names.length ? names : Object.keys(devices)
}

// MARK: Chrome

async function startChrome() {
  const port = 9300 + Math.floor(Math.random() * 600)
  const profile = mkdtempSync(path.join(tmpdir(), 'vela-app-store-chrome-'))
  const chrome = spawn(chromePath, [
    '--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
    '--hide-scrollbars', '--force-color-profile=srgb', '--force-device-scale-factor=1',
    '--disable-lcd-text', '--no-first-run', '--no-default-browser-check', 'about:blank',
  ], { stdio: 'ignore' })
  let version
  for (let i = 0; i < 100 && !version; i++) {
    try { version = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json() } catch { await sleep(100) }
  }
  if (!version) {
    chrome.kill()
    throw new Error(`Chrome didn't start (${chromePath})`)
  }
  const exited = new Promise((resolve) => chrome.once('exit', resolve))
  return {
    port,
    async stop() {
      chrome.kill()
      await Promise.race([exited, sleep(5000)])
      try { rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }) } catch {}
    },
  }
}

async function openTab(chrome) {
  const target = await (await fetch(`http://127.0.0.1:${chrome.port}/json/new?about:blank`, { method: 'PUT' })).json()
  const ws = new WebSocket(target.webSocketDebuggerUrl)
  await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject })
  let id = 0
  const pending = new Map()
  const errors = []
  ws.onmessage = (message) => {
    const data = JSON.parse(message.data)
    if (data.id && pending.has(data.id)) {
      pending.get(data.id)(data)
      pending.delete(data.id)
    } else if (data.method === 'Runtime.exceptionThrown') {
      errors.push(data.params.exceptionDetails?.exception?.description || data.params.exceptionDetails?.text)
    }
  }
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    const i = ++id
    pending.set(i, (reply) => reply.error ? reject(new Error(`${method}: ${reply.error.message}`)) : resolve(reply.result))
    ws.send(JSON.stringify({ id: i, method, params }))
  })
  const evaluate = async (expression) => {
    const result = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true })
    if (result.exceptionDetails) throw new Error(result.exceptionDetails.exception?.description || result.exceptionDetails.text)
    return result.result.value
  }
  return { send, evaluate, errors, close: () => ws.close() }
}

/// A tab showing the template at `width` × `height`, one CSS pixel to a
/// frame pixel.
async function templateTab(chrome, width, height) {
  const tab = await openTab(chrome)
  await tab.send('Page.enable')
  await tab.send('Runtime.enable')
  await tab.send('DOM.enable')
  await tab.send('CSS.enable')
  await tab.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false })
  await tab.send('Page.navigate', { url: template })
  for (let i = 0; i < 200; i++) {
    try {
      if (await tab.evaluate(`document.readyState === 'complete' && typeof window.frame === 'function'`)) return tab
    } catch {}
    await sleep(50)
  }
  throw new Error(`The template didn't load (${template})`)
}

// MARK: Colors

function rgb(css) {
  const hex = css.trim().match(/^#([0-9a-f]{6})$/i)
  if (hex) {
    const v = parseInt(hex[1], 16)
    return { r: v >> 16, g: (v >> 8) & 255, b: v & 255, a: 1 }
  }
  const fn = css.match(/rgba?\(([^)]+)\)/)
  if (!fn) throw new Error(`Can't read the color ${css}`)
  const [r, g, b, a = 1] = fn[1].split(/[ ,/]+/).filter(Boolean).map(Number)
  return { r, g, b, a }
}

function over(top, bottom) {
  const a = top.a
  return { r: top.r * a + bottom.r * (1 - a), g: top.g * a + bottom.g * (1 - a), b: top.b * a + bottom.b * (1 - a), a: 1 }
}

function luminance({ r, g, b }) {
  const channel = (v) => {
    const c = v / 255
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
  }
  return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
}

function contrast(a, b) {
  const [l1, l2] = [luminance(a), luminance(b)].sort((x, y) => y - x)
  return (l1 + 0.05) / (l2 + 0.05)
}

/// The caption's lowest contrast anywhere on its band: against both ends
/// of the band's gradient, with and without the accent's glow over them.
async function captionContrast(tab) {
  const colors = await tab.evaluate(`(() => {
    const band = getComputedStyle(document.getElementById('band'))
    const read = (name) => band.getPropertyValue(name)
    return {
      title: getComputedStyle(document.getElementById('title')).color,
      line: getComputedStyle(document.getElementById('line')).color,
      lineShown: getComputedStyle(document.getElementById('line')).display !== 'none',
      deep: read('--band-deep'), lit: read('--band-lit'), glow: read('--glow'),
    }
  })()`)
  const grounds = []
  for (const end of [colors.deep, colors.lit]) grounds.push(rgb(end), over(rgb(colors.glow), rgb(end)))
  const lowest = (text) => Math.min(...grounds.map((ground) => contrast(over(rgb(text), ground), ground)))
  return { title: lowest(colors.title), line: colors.lineShown ? lowest(colors.line) : null }
}

/// The fonts Chrome drew the title and the line with.
async function captionFonts(tab) {
  const { root } = await tab.send('DOM.getDocument', { depth: 0 })
  const fonts = {}
  const lineShown = await tab.evaluate(`getComputedStyle(document.getElementById('line')).display !== 'none'`)
  for (const id of lineShown ? ['title', 'line'] : ['title']) {
    const { nodeId } = await tab.send('DOM.querySelector', { nodeId: root.nodeId, selector: `#${id}` })
    const { fonts: used } = await tab.send('CSS.getPlatformFontsForNode', { nodeId })
    fonts[id] = used.map((font) => font.familyName || font.postScriptName)
  }
  return fonts
}

// MARK: Frames

/// The images a frame shows: file URLs of its captures.
function screensFor(device, index, frame, capturesDir) {
  const n = pad(index + 1)
  const file = (name) => {
    const full = path.join(capturesDir, device, `${name}.png`)
    if (!existsSync(full)) throw new Error(`no capture ${path.join(device, `${name}.png`)}`)
    return pathToFileURL(full).href
  }
  const screens = {}
  if (frame.theme === 'split') {
    screens.night = file(`${n}-night`)
    screens.day = file(`${n}-day`)
  } else {
    screens[frame.theme] = file(`${n}-${frame.theme}`)
    if (frame.screen.window) screens.window = file(`${n}-${frame.theme}-window`)
  }
  return screens
}

function frameData(device, frame, extra = {}) {
  const spec = devices[device]
  return {
    device,
    width: spec.width,
    height: spec.height,
    scale: spec.scale,
    theme: frame.theme,
    title: frame.title,
    line: frame.line,
    // The Mac's window is captured to fit the screen exactly; an iPhone's
    // or iPad's whole screen runs on below the frame.
    exactHeight: device === 'mac',
    ...extra,
  }
}

async function layout(capturesDir, names) {
  const chrome = await startChrome()
  const result = {}
  try {
    for (const device of names) {
      const spec = devices[device]
      const tab = await templateTab(chrome, spec.width, spec.height)
      let tallest = 0
      for (const frame of frames[device]) {
        await tab.evaluate(`window.frame(${JSON.stringify(frameData(device, frame))})`)
        tallest = Math.max(tallest, await tab.evaluate('window.naturalBandHeight()'))
      }
      tab.close()
      // Whole pixels, and even, so the Mac's screen is whole points.
      let band = Math.ceil(tallest)
      if (band % 2) band += 1
      const screen = spec.height - band
      result[device] = { band, screen, points: [spec.width / spec.scale, screen / spec.scale] }
      console.log(`${spec.name}: bands ${band} px, screens ${spec.width} × ${screen} px`)
    }
  } finally {
    await chrome.stop()
  }
  mkdirSync(capturesDir, { recursive: true })
  const file = path.join(capturesDir, 'layout.json')
  const saved = existsSync(file) ? JSON.parse(readFileSync(file, 'utf8')) : {}
  writeFileSync(file, JSON.stringify({ ...saved, ...result }, null, 2) + '\n')
}

function shellWord(word) {
  return /^[\w@%+=:,./-]+$/.test(word) ? word : `'${String(word).replaceAll("'", `'\\''`)}'`
}

function captures(device, layoutFile) {
  if (!devices[device]) usage(`No device called ${device}.`)
  const layout = JSON.parse(readFileSync(layoutFile, 'utf8'))[device]
  if (!layout) usage(`${layoutFile} has no layout for ${device}; run layout first.`)
  frames[device].forEach((frame, index) => {
    const n = pad(index + 1)
    const screen = frame.screen
    for (const theme of frame.theme === 'split' ? ['night', 'day'] : [frame.theme]) {
      const size = device === 'mac' ? `${layout.points[0]}x${layout.points[1]}` : '-'
      const line = [`${n}-${theme}`, screen.test ? 'test' : 'launch', theme, size, screen.contentSize || '-', screen.test || '-', ...(screen.args || [])]
      console.log(line.map(shellWord).join(' '))
      if (screen.window) {
        const window = [`${n}-${theme}-window`, 'window', theme, screen.window.size.join('x'), '-', '-', ...screen.window.args]
        console.log(window.map(shellWord).join(' '))
      }
    }
  })
}

/// Saves PNGs without an alpha channel, checking each one's size
/// (png.swift): [from, to, "WxH"] triples.
async function flatten(jobs) {
  if (!jobs.length) return
  await new Promise((resolve, reject) => {
    const child = spawn('swift', [path.join(here, 'png.swift'), 'flatten', ...jobs.flat()], { stdio: ['ignore', 'inherit', 'inherit'] })
    child.on('exit', (code) => code === 0 ? resolve() : reject(new Error(`png.swift flatten failed (${code})`)))
  })
}

async function render(capturesDir, outDir, reviewDir, names) {
  const layoutFile = path.join(capturesDir, 'layout.json')
  if (!existsSync(layoutFile)) usage(`No ${layoutFile}: run layout (render.sh does) first.`)
  const layouts = JSON.parse(readFileSync(layoutFile, 'utf8'))
  const work = mkdtempSync(path.join(tmpdir(), 'vela-app-store-frames-'))
  const chrome = await startChrome()
  const report = []
  let failed = 0
  try {
    for (const device of names) {
      const spec = devices[device]
      const bandHeight = layouts[device]?.band
      if (!bandHeight) throw new Error(`layout.json has no layout for ${device}`)
      // Only this run's frames: one that fails leaves no older file behind.
      rmSync(path.join(outDir, device), { recursive: true, force: true })
      rmSync(path.join(reviewDir, 'bands', device), { recursive: true, force: true })
      rmSync(path.join(reviewDir, `contact-${device}.png`), { force: true })
      mkdirSync(path.join(outDir, device), { recursive: true })
      mkdirSync(path.join(reviewDir, 'bands', device), { recursive: true })
      const tab = await templateTab(chrome, spec.width, spec.height)
      const jobs = []
      const made = []
      for (const [index, frame] of frames[device].entries()) {
        const n = pad(index + 1)
        const label = `${spec.name} ${n}`
        let screens
        try {
          screens = screensFor(device, index, frame, capturesDir)
          await tab.evaluate(`window.frame(${JSON.stringify(frameData(device, frame, { screens, bandHeight }))})`)
        } catch (error) {
          console.error(`${label} FAILED: ${error.message}`)
          failed++
          continue
        }
        const checked = await tab.evaluate(`window.check(${JSON.stringify(frameData(device, frame))})`)
        const problems = [...checked.problems]
        const ratio = await captionContrast(tab)
        if (ratio.title < 3) problems.push(`the title's contrast is ${ratio.title.toFixed(2)}:1, under 3:1`)
        if (ratio.line !== null && ratio.line < 4.5) problems.push(`the line's contrast is ${ratio.line.toFixed(2)}:1, under 4.5:1`)
        const fonts = await captionFonts(tab)
        for (const [part, used] of Object.entries(fonts)) {
          if (!used.length || !used.every((family) => /SF|System Font/i.test(family))) {
            problems.push(`the ${part} is in ${used.join(', ') || 'no font'}, not SF Pro`)
          }
        }
        problems.push(...tab.errors.splice(0))
        if (problems.length) {
          console.error(`${label} FAILED: ${frame.title}`)
          for (const problem of problems) console.error(`  - ${problem}`)
          failed++
          continue
        }
        console.log(`${label}: ${frame.title} (band ${checked.band.height} px; title ${checked.title.lines} line(s), line ${checked.line.lines}; contrast ${ratio.title.toFixed(1)}:1${ratio.line === null ? '' : ` and ${ratio.line.toFixed(1)}:1`}; ${fonts.title[0]})`)
        report.push({
          device, frame: n, theme: frame.theme, title: frame.title, line: frame.line, band: checked.band.height,
          lines: { title: checked.title.lines, line: checked.line.lines },
          contrast: { title: +ratio.title.toFixed(2), line: ratio.line === null ? null : +ratio.line.toFixed(2) }, fonts,
        })
        const raw = path.join(work, `${device}-${n}.png`)
        const shot = await tab.send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width: spec.width, height: spec.height, scale: 1 } })
        writeFileSync(raw, Buffer.from(shot.data, 'base64'))
        jobs.push([raw, path.join(outDir, device, `${n}.png`), `${spec.width}x${spec.height}`])
        // The band at full size, with a little of the screen under it.
        const cropHeight = Math.min(spec.height, Math.round(checked.band.height + spec.height * 0.06))
        const crop = await tab.send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width: spec.width, height: cropHeight, scale: 1 } })
        const rawCrop = path.join(work, `${device}-${n}-band.png`)
        writeFileSync(rawCrop, Buffer.from(crop.data, 'base64'))
        jobs.push([rawCrop, path.join(reviewDir, 'bands', device, `${n}.png`), `${spec.width}x${cropHeight}`])
        made.push({ n, frame })
      }
      tab.close()
      await flatten(jobs)
      if (made.length) await contactSheet(chrome, device, made, outDir, reviewDir)
    }
  } finally {
    await chrome.stop()
    rmSync(work, { recursive: true, force: true })
  }
  const reportFile = path.join(reviewDir, 'report.json')
  const saved = existsSync(reportFile) ? JSON.parse(readFileSync(reportFile, 'utf8')).filter((entry) => !names.includes(entry.device)) : []
  writeFileSync(reportFile, JSON.stringify([...saved, ...report], null, 2) + '\n')
  if (failed) {
    console.error(`${failed} frame(s) failed.`)
    process.exit(1)
  }
}

function escapeHTML(text) {
  return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
}

/// Every frame of a device, small, numbered and captioned, for review.
async function contactSheet(chrome, device, made, outDir, reviewDir) {
  const spec = devices[device]
  const thumb = { mac: 560, iphone: 300, ipad: 520 }[device]
  const thumbHeight = Math.round(thumb * spec.height / spec.width)
  const columns = 5
  const rows = Math.ceil(made.length / columns)
  const width = columns * thumb + (columns + 1) * 24
  const height = 64 + rows * (thumbHeight + 90) + 8
  const cells = made.map(({ n, frame }) => `
    <figure>
      <img src="${pathToFileURL(path.join(outDir, device, `${n}.png`)).href}" width="${thumb}" height="${thumbHeight}" alt="">
      <figcaption><b>${n}</b> ${frame.theme === 'split' ? 'Night and Day' : frame.theme === 'day' ? 'Day' : 'Night'} · ${escapeHTML(frame.title)}</figcaption>
    </figure>`).join('')
  const html = `<!doctype html><meta charset="utf-8"><style>
    body { margin: 0; background: #1B1F2B; color: #D4DEEF; font: 500 15px system-ui; }
    h1 { margin: 0; padding: 22px 24px 0; font-size: 20px; }
    main { display: grid; grid-template-columns: repeat(${columns}, ${thumb}px); gap: 24px; padding: 18px 24px 24px; }
    figure { margin: 0; display: flex; flex-direction: column; gap: 10px; }
    img { display: block; border-radius: 6px; box-shadow: 0 0 0 1px #3D4662; }
    figcaption { line-height: 1.35; }
    b { color: #1AC3FF; }
  </style><h1>${spec.name} · ${spec.width} × ${spec.height}</h1><main>${cells}</main>`
  const sheetFile = path.join(reviewDir, `.contact-${device}.html`)
  writeFileSync(sheetFile, html)
  const tab = await openTab(chrome)
  await tab.send('Page.enable')
  await tab.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false })
  await tab.send('Page.navigate', { url: pathToFileURL(sheetFile).href })
  for (let i = 0; i < 200; i++) {
    try {
      if (await tab.evaluate(`document.readyState === 'complete' && [...document.images].every((img) => img.complete)`)) break
    } catch {}
    await sleep(100)
  }
  const shot = await tab.send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width, height, scale: 1 } })
  const sheet = path.join(reviewDir, `contact-${device}.png`)
  writeFileSync(sheet, Buffer.from(shot.data, 'base64'))
  tab.close()
  rmSync(sheetFile, { force: true })
  console.log(`Contact sheet: ${sheet}`)
}

// MARK: Main

const [command, ...rest] = process.argv.slice(2)
try {
  switch (command) {
    case 'layout':
      if (!rest[0]) usage()
      await layout(path.resolve(rest[0]), pickDevices(rest.slice(1)))
      break
    case 'captures':
      if (rest.length !== 2) usage()
      captures(rest[0], rest[1])
      break
    case 'render':
      if (rest.length < 3) usage()
      await render(path.resolve(rest[0]), path.resolve(rest[1]), path.resolve(rest[2]), pickDevices(rest.slice(3)))
      break
    default:
      usage(command && !['--help', '-h'].includes(command) ? `Unknown command ${command}.` : undefined)
  }
} catch (error) {
  console.error(error.message)
  process.exit(1)
}
