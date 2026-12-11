<script setup lang="ts">
// Words for some devices only, inside a sentence (see devices.mts):
//
//   Open it with <Device mac><kbd>⌘J</kbd></Device><Device touch>Discover</Device>.
//
// Hidden by CSS on devices other than the one the page shows (<html
// data-showing>). With no device known, every one shows, followed by its
// device in parentheses. Never inside a heading: its text would change the
// heading's anchor.
import { computed } from 'vue'
import { useData } from 'vitepress'
import { DEVICES, type Device } from '../deviceRules'

const props = defineProps<{ mac?: boolean; iphone?: boolean; ipad?: boolean; touch?: boolean }>()
const { page } = useData()

const devices = computed((): Device[] => {
  const chosen = DEVICES.filter((device) => props[device] || (device !== 'mac' && props.touch))
  // <Device iphnoe> would hide its words on every device: fail the build instead.
  if (chosen.length === 0) throw new Error(`${page.value.relativePath}: <Device> needs its devices, like <Device mac> or <Device touch>`)
  return chosen
})

const label = computed(() => {
  const names = devices.value.map((device) => ({ mac: 'Mac', iphone: 'iPhone', ipad: 'iPad' })[device])
  return names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names.at(-1)}` : names[0]
})
</script>

<template>
  <span class="device-only device-inline" :data-devices="devices.join(' ')" :data-label="label"><slot /></span>
</template>
