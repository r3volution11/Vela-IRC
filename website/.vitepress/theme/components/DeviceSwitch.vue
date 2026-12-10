<script setup lang="ts">
// Mac · iPhone · iPad: which device's steps the site shows (devices.mts).
// A radio group: arrow keys move and choose, as in any radio group. The
// choice goes on <html data-device>, which every page's CSS follows, and is
// remembered in this browser only (localStorage), never sent anywhere.
//
// It reads the device after mounting, so the server's HTML and the first
// render match; until then CSS marks the selected button from the same
// attribute, so it never flashes.
import { onBeforeUnmount, onMounted, ref } from 'vue'

defineProps<{ label?: string }>()

const DEVICES = [
  { id: 'mac', name: 'Mac' },
  { id: 'iphone', name: 'iPhone' },
  { id: 'ipad', name: 'iPad' },
] as const
type DeviceID = (typeof DEVICES)[number]['id']

const current = ref<DeviceID | null>(null)
const buttons = ref<HTMLButtonElement[]>([])

const read = () => {
  const device = document.documentElement.dataset.device
  current.value = DEVICES.some((d) => d.id === device) ? (device as DeviceID) : null
}

function choose(id: DeviceID, focus = false) {
  document.documentElement.dataset.device = id
  try {
    localStorage.setItem('vela-device', id)
  } catch {
    // Private browsing or blocked storage: the choice lasts for this page.
  }
  current.value = id
  window.dispatchEvent(new CustomEvent('vela-device'))
  if (focus) buttons.value[DEVICES.findIndex((d) => d.id === id)]?.focus()
}

function onKey(event: KeyboardEvent, index: number) {
  const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key]
  const to = event.key === 'Home' ? 0 : event.key === 'End' ? DEVICES.length - 1 : step === undefined ? undefined : (index + step + DEVICES.length) % DEVICES.length
  if (to === undefined) return
  event.preventDefault()
  choose(DEVICES[to].id, true)
}

onMounted(() => {
  read()
  window.addEventListener('vela-device', read)
})
onBeforeUnmount(() => window.removeEventListener('vela-device', read))
</script>

<template>
  <div class="device-switch" role="radiogroup" :aria-label="label ?? 'Showing Steps For'">
    <button
      v-for="(device, index) in DEVICES"
      :key="device.id"
      ref="buttons"
      type="button"
      role="radio"
      :data-device="device.id"
      :aria-checked="current === device.id"
      :tabindex="(current ?? 'mac') === device.id ? 0 : -1"
      @click="choose(device.id)"
      @keydown="onKey($event, index)"
    >
      {{ device.name }}
    </button>
  </div>
</template>
