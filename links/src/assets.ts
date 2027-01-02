// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// The generator's styles and its small script. Every form works without the
// script: it adds the copy buttons, the preview of a new link's address, the
// PNG download and filters that apply as you choose them.

export const STYLES = `
:root { color-scheme: dark; --bg: #222634; --card: #2a2f41; --field: #222738; --line: #3a4159; --edge: #858fac; --ink: #d4deef; --strong: #eeffff; --soft: #a5afce; --key: #1ac3ff; --onkey: #07151e; --bad: #ff8c9b; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 16px/1.5 system-ui; }
header, main { max-width: 1180px; margin: 0 auto; padding: 0 20px; }
header { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 24px; padding-top: 20px; padding-bottom: 20px; }
header strong { color: var(--strong); font-size: 20px; margin-right: auto; }
nav { display: flex; flex-wrap: wrap; align-items: center; gap: 4px 20px; }
nav a { padding: 8px 0; }
nav a[aria-current]:not(.main) { color: var(--strong); font-weight: 600; text-decoration: none; }
main { padding-bottom: 64px; }
h1, h2 { color: var(--strong); line-height: 1.2; text-wrap: balance; }
h1 { font-size: 28px; margin: 12px 0 20px; overflow-wrap: anywhere; }
h2 { font-size: 20px; margin: 36px 0 12px; }
a { color: var(--key); text-underline-offset: 3px; }
button, .button { display: inline-flex; align-items: center; justify-content: center; min-height: 40px; padding: 0 16px; border: 1px solid var(--edge); border-radius: 8px; background: none; color: var(--ink); font: 600 15px/1 system-ui; text-decoration: none; white-space: nowrap; cursor: pointer; }
.main { border-color: var(--key); background: var(--key); color: var(--onkey); }
button.small { min-height: 28px; padding: 0 10px; font-size: 13px; }
:focus-visible { outline: 2px solid var(--key); outline-offset: 2px; }
input[type=text], input[type=url], input[type=search], input[type=datetime-local], select, textarea { width: 100%; min-height: 40px; padding: 8px 10px; border: 1px solid var(--edge); border-radius: 8px; background: var(--field); color: var(--ink); font: 400 16px/1.5 system-ui; }
::placeholder { color: var(--soft); opacity: 1; }
input[type=datetime-local] { width: auto; }
input[type=checkbox] { width: 18px; height: 18px; margin: 0; accent-color: var(--key); }
label, legend { font-weight: 600; }
small, .soft { color: var(--soft); font-size: 14px; font-weight: 400; }
label small { display: block; margin-bottom: 4px; }
fieldset { border: 0; margin: 0; padding: 0; }
legend { padding: 0; margin-bottom: 6px; }
.stack { display: grid; gap: 18px; max-width: 620px; }
.checks { display: flex; flex-wrap: wrap; gap: 10px 24px; }
.checks label { display: inline-flex; align-items: center; gap: 8px; min-height: 28px; font-weight: 400; }
.row { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }
.note { padding: 14px 16px; border: 1px solid var(--key); border-radius: 10px; margin: 0 0 24px; }
.note.bad { border-color: var(--bad); }
.note p { margin: 0 0 8px; }
.note p:last-child { margin: 0; }
.bad-text { color: var(--bad); }
.tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 12px; margin: 0 0 24px; padding: 0; }
.tiles div { padding: 14px 16px; border-radius: 10px; background: var(--card); }
.tiles dt { color: var(--soft); font-size: 14px; }
.tiles dd { margin: 0; }
.tiles dd:first-of-type { color: var(--strong); font-size: 28px; font-weight: 600; line-height: 1.3; }
.filters { display: grid; grid-template-columns: 2fr repeat(4, 1fr) auto; gap: 12px; align-items: end; margin-bottom: 16px; }
.filters label { font-size: 14px; }
.scroll { overflow-x: auto; }
table { width: 100%; border-collapse: collapse; }
caption { text-align: left; color: var(--soft); font-size: 14px; padding-bottom: 8px; }
th, td { padding: 10px 14px 10px 0; border-bottom: 1px solid var(--line); text-align: left; vertical-align: top; }
th { color: var(--soft); font-size: 14px; white-space: nowrap; }
.n + :not(.n) { padding-left: 10px; }
.n { text-align: right; font-variant-numeric: tabular-nums; }
td small { display: block; }
.short { font-weight: 600; white-space: nowrap; margin-right: 8px; }
.chart { display: block; width: 100%; height: auto; }
.chart .bar { fill: var(--key); }
.chart .hit { fill: transparent; }
.chart g:hover .hit { fill: #ffffff14; }
.chart text { fill: var(--soft); font: 12px system-ui; }
.chart line { stroke: var(--line); }
.meter { min-width: 140px; }
.meter i { display: block; height: 14px; min-width: 2px; border-radius: 0 4px 4px 0; background: var(--key); }
.two { display: grid; grid-template-columns: minmax(0, 1fr) 260px; gap: 32px; align-items: start; }
.qr { display: block; width: 100%; max-width: 240px; border-radius: 8px; }
details summary { cursor: pointer; font-weight: 600; min-height: 32px; }
details .stack { margin-top: 12px; }
.cards { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 20px; }
.card { padding: 4px 20px 20px; border-radius: 12px; background: var(--card); }
.card h2 { margin-top: 16px; }
.said { white-space: pre-wrap; overflow-wrap: anywhere; padding: 12px 0; }
.old { border-top: 1px solid var(--line); padding-top: 8px; margin-top: 12px; }
.over { color: var(--bad); font-weight: 600; }
textarea { field-sizing: content; }
textarea[data-network] { min-height: 220px; }
.picture { display: grid; grid-template-columns: 180px minmax(0, 1fr); gap: 16px; align-items: start; }
.picture img { width: 100%; border-radius: 8px; }
@media (max-width: 860px) { .cards { grid-template-columns: minmax(0, 1fr); } .filters { grid-template-columns: 1fr 1fr; } .filters label:first-child { grid-column: 1 / -1; } .two { grid-template-columns: minmax(0, 1fr); } }
@media (max-width: 640px) { .chart text { font-size: 20px; } }
@media (forced-colors: active) { .chart .bar { fill: CanvasText; } .meter i { background: CanvasText; } }
`

export const SCRIPT = String.raw`
const say = document.getElementById('say')
document.addEventListener('click', async (event) => {
  const button = event.target.closest('button[data-copy], button[data-png]')
  if (!button) return
  const was = button.textContent
  if (button.dataset.png) {
    const image = new Image()
    image.src = '/qr/' + button.dataset.png + '.svg'
    await image.decode()
    const canvas = document.createElement('canvas')
    canvas.width = canvas.height = 1200
    const draw = canvas.getContext('2d')
    draw.imageSmoothingEnabled = false
    draw.drawImage(image, 0, 0, 1200, 1200)
    const link = document.createElement('a')
    link.download = 'vela-' + button.dataset.png + '.png'
    link.href = canvas.toDataURL('image/png')
    link.click()
    return
  }
  let done = 'Copied'
  try { await navigator.clipboard.writeText(button.dataset.copy) } catch { done = 'Not copied' }
  button.textContent = done
  say.textContent = done
  setTimeout(() => { button.textContent = was; say.textContent = '' }, 1500)
})
for (const field of document.querySelectorAll('[data-script]')) field.hidden = false

const filters = document.querySelector('form.filters')
if (filters) {
  filters.addEventListener('change', (event) => { if (event.target.tagName === 'SELECT') filters.requestSubmit() })
  // Empty filters stay out of the address, so it reads well as a bookmark.
  filters.addEventListener('submit', () => { for (const field of filters.elements) if (field.name && !field.value) field.disabled = true })
  addEventListener('pageshow', () => { for (const field of filters.elements) field.disabled = false })
}
const all = document.getElementById('all')
if (all) {
  const boxes = [...document.querySelectorAll('input[name=slug]')]
  const sync = () => {
    const on = boxes.filter((box) => box.checked).length
    all.checked = on > 0 && on === boxes.length
    all.indeterminate = on > 0 && on < boxes.length
  }
  all.addEventListener('change', () => { for (const box of boxes) box.checked = all.checked })
  for (const box of boxes) box.addEventListener('change', sync)
}
for (const at of document.querySelectorAll('[data-at]')) {
  at.textContent = new Date(Number(at.dataset.at)).toLocaleString('en-US', { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })
}
for (const zone of document.querySelectorAll('[data-zone]')) {
  const part = new Intl.DateTimeFormat('en-US', { timeZoneName: 'long' }).formatToParts().find((one) => one.type === 'timeZoneName')
  zone.textContent = part ? part.value : 'your time zone'
}
let unsaved = false
for (const area of document.querySelectorAll('textarea[data-network]')) {
  const count = document.querySelector('[data-count="' + area.id + '"]')
  const show = () => {
    const length = postLength(area.value, area.dataset.network), over = length - area.dataset.limit
    count.textContent = length + ' of ' + area.dataset.limit + (over > 0 ? ', ' + over + ' too long' : '')
    count.classList.toggle('over', over > 0)
  }
  area.addEventListener('input', () => { unsaved = true; show() })
  show()
}
document.addEventListener('click', (event) => {
  const button = event.target.closest('[data-into]')
  if (!button) return
  const area = document.getElementById(button.dataset.into)
  area.focus()
  // A link goes on a line of its own at the end, once.
  const link = button.dataset.insert
  if (link === undefined) area.value = button.dataset.restore
  else if (!area.value.includes(link)) area.value = (area.value.trimEnd() + '\n\n' + link).trimStart()
  area.dispatchEvent(new Event('input'))
})
document.addEventListener('click', async (event) => {
  const button = event.target.closest('[data-copy-from], [data-compose]')
  if (!button) return
  const text = document.getElementById(button.dataset.copyFrom || button.dataset.compose).value.trim()
  if (button.dataset.compose) return void open('https://x.com/intent/post?text=' + encodeURIComponent(text), '_blank', 'noopener')
  const was = button.textContent
  let done = 'Copied'
  try { await navigator.clipboard.writeText(text) } catch { done = 'Not copied' }
  button.textContent = say.textContent = done
  setTimeout(() => { button.textContent = was; say.textContent = '' }, 1500)
})
document.addEventListener('submit', (event) => {
  const button = event.submitter
  const version = event.target.closest('form[data-version]')
  if (version && button.value === 'schedule') {
    const when = version.querySelector('[data-when]')
    const at = when.value ? new Date(when.value).getTime() : NaN
    when.setCustomValidity(at > Date.now() ? '' : 'Pick a time that’s still to come.')
    if (!when.reportValidity()) return event.preventDefault()
    version.elements.at.value = at
  }
  // The other network's words are in a form of their own.
  const others = [...document.querySelectorAll('textarea[data-network]')].filter((area) => !event.target.contains(area) && area.value !== area.defaultValue)
  if (others.length && !confirm('The other text on this page has changes that aren’t saved. Go on without them?')) return event.preventDefault()
  if (button?.dataset.sure && !confirm(button.dataset.sure)) return event.preventDefault()
  unsaved = false
})
document.addEventListener('input', (event) => { if (event.target.matches('[data-when]')) event.target.setCustomValidity('') })
addEventListener('beforeunload', (event) => { if (unsaved) event.preventDefault() })
const form = document.getElementById('new')
if (form) {
  const preview = document.getElementById('preview')
  const show = () => {
    const data = new FormData(form)
    const tidy = (text) => String(text || '').trim().toLowerCase().replace(/\s+/g, '-')
    const name = tidy(data.get('name'))
    const places = [...form.querySelectorAll('input[name=network]:checked')].map((box) => [box.dataset.label, box.dataset.ending])
    const other = tidy(data.get('place'))
    if (other) places.push([other, other])
    if (!places.length) places.push(['', ''])
    preview.textContent = places.map(([label, ending]) =>
      (label ? label + ': ' : '') + 'go.velairc.app/' + (name ? name + (ending ? '-' + ending : '') : '(three random letters)')).join('\n')
  }
  form.addEventListener('input', show)
  show()
}
`
