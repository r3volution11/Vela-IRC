<script setup lang="ts">
// Showing Steps For: Mac · iPhone · iPad, a radio group (DeviceBar.vue puts
// it above a page's title). Choosing a device shows its steps on this page
// and every other, and is remembered in this browser only (deviceState.ts).
//
// A device the page has no instructions for stays in the group, off
// (aria-disabled, but still focusable): hovering, focusing, clicking or
// tapping it opens a popover saying so, with the page to read instead.
// VoiceOver reads the same words as the button's description. The popover
// closes with Esc, a click or tap outside, or when the pointer or focus
// leaves it.
//
// Arrow keys move between the buttons and choose, as in any radio group;
// on a device that's off they only move, opening its popover, and Tab from
// there reaches the popover's link.
//
// Which button is checked comes from <html data-showing> in CSS until the
// switch has mounted, so the server's HTML and the first render match and
// nothing flashes.
import { computed, nextTick, onBeforeUnmount, onMounted, ref, useId } from 'vue'
import { withBase } from 'vitepress'
import { DEVICES, deviceName, missingReason, type Coverage, type Device } from '../deviceRules'
import { chooseDevice, showingDevice } from '../deviceState'

const props = defineProps<{ coverage: Coverage; title: string; labelledby?: string }>()

const id = useId()
const mounted = ref(false)
const buttons = ref<HTMLButtonElement[]>([])
const wrap = ref<HTMLElement>()
const popover = ref<HTMLElement>()

const isOff = (device: Device) => props.coverage.missing.includes(device)
const checked = computed(() => (mounted.value ? showingDevice.value : null))
/** The one button Tab reaches: the checked one, else the page's first device. */
const tabStop = computed(() => checked.value ?? props.coverage.devices[0] ?? 'mac')
const reasons = computed(() =>
  Object.fromEntries(props.coverage.missing.map((device) => [device, missingReason(props.title, device, props.coverage)])),
)
/** The popover's words as one line, for VoiceOver to read with the button. */
const description = (device: Device) => {
  const reason = reasons.value[device]
  return reason.alternative ? `${reason.text} ${reason.lead} ${reason.alternative.text}.` : reason.text
}

// The popover: which device it's for, and whether a click or tap opened it
// (it then stays until dismissed, rather than closing when the pointer leaves).
const open = ref<Device | null>(null)
const pinned = ref(false)
const placement = ref({ left: '0px', arrow: '50%', ready: false })
let closeTimer: ReturnType<typeof setTimeout> | undefined
let openTimer: ReturnType<typeof setTimeout> | undefined
/** Closed with Esc: its button's focus doesn't open it again until focus moves on. */
let dismissed: Device | null = null

function show(device: Device, pin = false) {
  clearTimeout(closeTimer)
  clearTimeout(openTimer)
  if (open.value !== device) placement.value = { ...placement.value, ready: false }
  open.value = device
  pinned.value = pin || (pinned.value && open.value === device)
  nextTick(place)
}

function hide() {
  clearTimeout(closeTimer)
  clearTimeout(openTimer)
  open.value = null
  pinned.value = false
}

/** Under the button, inside the page's column and the window, its arrow pointing at the button. */
function place() {
  const button = buttons.value[DEVICES.indexOf(open.value as Device)]
  if (!button || !wrap.value || !popover.value) return
  const box = wrap.value.getBoundingClientRect()
  const target = button.getBoundingClientRect()
  const width = popover.value.offsetWidth
  const center = target.left + target.width / 2
  const viewport = document.documentElement.clientWidth
  const column = (wrap.value.closest('.device-bar') ?? document.documentElement).getBoundingClientRect()
  const min = Math.max(16, column.left)
  const max = Math.min(viewport - 16, column.right)
  const left = Math.max(min, Math.min(center - width / 2, max - width))
  placement.value = { left: `${left - box.left}px`, arrow: `${center - left}px`, ready: true }
}

function choose(device: Device, focus = false) {
  hide()
  chooseDevice(device)
  if (focus) buttons.value[DEVICES.indexOf(device)]?.focus()
}

function onClick(device: Device) {
  if (!isOff(device)) return choose(device)
  // Safari doesn't focus a button on click; focus it, so Esc and Tab work from here.
  dismissed = device
  buttons.value[DEVICES.indexOf(device)]?.focus()
  dismissed = null
  if (open.value === device && pinned.value) hide()
  else show(device, true)
}

function onKey(event: KeyboardEvent, index: number) {
  if (event.key === 'Escape' && open.value) {
    event.preventDefault()
    dismissed = open.value
    hide()
    return
  }
  const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key]
  const to = event.key === 'Home' ? 0 : event.key === 'End' ? DEVICES.length - 1 : step === undefined ? undefined : (index + step + DEVICES.length) % DEVICES.length
  if (to === undefined) return
  event.preventDefault()
  const device = DEVICES[to]
  // A device that's off only takes focus, which opens its popover; so does
  // the one already shown, so passing over it doesn't change the visitor's
  // own device (on a page about the Mac, an iPhone visitor's stays iPhone
  // until they click or press Space on Mac).
  if (isOff(device) || device === checked.value) buttons.value[to]?.focus()
  else choose(device, true)
}

function onFocus(device: Device) {
  if (dismissed === device) return
  dismissed = null
  if (isOff(device)) show(device, pinned.value && open.value === device)
  else if (open.value) hide()
}

/** Focus leaving the switch and the popover closes it; moving between them doesn't. */
function onFocusOut(event: FocusEvent) {
  const next = event.relatedTarget as Node | null
  if (next && wrap.value?.contains(next)) return
  dismissed = null
  if (!pinned.value) hide()
}

/** Whether focus is on the open popover's button or in the popover: it then stays when the pointer leaves. */
function focusHolds(): boolean {
  const active = document.activeElement
  if (!open.value || !active) return false
  return active === buttons.value[DEVICES.indexOf(open.value)] || !!popover.value?.contains(active)
}

function onPointerEnter(event: PointerEvent, device: Device) {
  if (event.pointerType !== 'mouse') return // touch and pen open it with a tap
  clearTimeout(closeTimer)
  if (!isOff(device)) return
  clearTimeout(openTimer)
  openTimer = setTimeout(() => show(device, pinned.value && open.value === device), open.value ? 0 : 120)
}

function onPointerLeave(event: PointerEvent) {
  if (event.pointerType !== 'mouse') return
  clearTimeout(openTimer)
  if (pinned.value || !open.value) return
  // Long enough to move onto the popover, which stays while it's hovered.
  closeTimer = setTimeout(() => {
    if (!focusHolds()) hide()
  }, 250)
}

function onPopoverEnter(event: PointerEvent) {
  if (event.pointerType === 'mouse') clearTimeout(closeTimer)
}

function onWrapKey(event: KeyboardEvent) {
  if (event.key !== 'Escape' || !open.value) return
  event.preventDefault()
  const device = open.value
  dismissed = device
  hide()
  buttons.value[DEVICES.indexOf(device)]?.focus()
}

function onOutside(event: PointerEvent) {
  if (open.value && !wrap.value?.contains(event.target as Node)) hide()
}

function onResize() {
  if (open.value) place()
}

onMounted(() => {
  mounted.value = true
  document.addEventListener('pointerdown', onOutside)
  window.addEventListener('resize', onResize)
})
onBeforeUnmount(() => {
  hide()
  document.removeEventListener('pointerdown', onOutside)
  window.removeEventListener('resize', onResize)
})
</script>

<template>
  <div ref="wrap" class="device-switch-wrap" @focusout="onFocusOut" @keydown="onWrapKey">
    <div class="device-switch" role="radiogroup" :aria-labelledby="labelledby" :aria-label="labelledby ? undefined : 'Showing Steps For'">
      <button
        v-for="(device, index) in DEVICES"
        :key="device"
        ref="buttons"
        type="button"
        role="radio"
        :data-device="device"
        :aria-checked="checked === device"
        :aria-disabled="isOff(device) ? 'true' : undefined"
        :aria-describedby="isOff(device) ? `${id}-why-${device}` : undefined"
        :tabindex="tabStop === device ? 0 : -1"
        @click="onClick(device)"
        @keydown="onKey($event, index)"
        @focus="onFocus(device)"
        @pointerenter="onPointerEnter($event, device)"
        @pointerleave="onPointerLeave"
      >
        {{ deviceName(device) }}
      </button>
    </div>
    <!-- Each button's description, for VoiceOver (hidden text still describes). -->
    <span v-for="device in coverage.missing" :id="`${id}-why-${device}`" :key="device" hidden>
{{ description(device) }}
    </span>
    <div
      v-if="open"
      ref="popover"
      class="device-why"
      :class="{ 'device-why--ready': placement.ready }"
      :style="{ left: placement.left, '--device-why-arrow': placement.arrow }"
      @pointerenter="onPopoverEnter"
      @pointerleave="onPointerLeave"
    >
      <p>
        {{ reasons[open].text }}
        <template v-if="reasons[open].alternative">
          {{ reasons[open].lead }}
          <a :href="withBase(reasons[open].alternative!.link)" @click="hide">{{ reasons[open].alternative!.text }}</a>.
        </template>
      </p>
    </div>
  </div>
</template>
