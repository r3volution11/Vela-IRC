<script setup lang="ts">
// Words for some devices only, inside a sentence (see devices.mts):
//
//   Open it with <Device mac><kbd>⌘J</kbd></Device><Device touch>Discover</Device>.
//
// Hidden by CSS on other devices. With no device set, every one shows,
// followed by its device in parentheses. Never inside a heading: its text
// would change the heading's anchor.
import { computed } from 'vue'

const props = defineProps<{ mac?: boolean; iphone?: boolean; ipad?: boolean; touch?: boolean }>()

const devices = computed(() => [
  props.mac && 'mac',
  (props.iphone || props.touch) && 'iphone',
  (props.ipad || props.touch) && 'ipad',
].filter(Boolean).join(' '))

const label = computed(() => {
  const names = [props.mac && 'Mac', (props.iphone || props.touch) && 'iPhone', (props.ipad || props.touch) && 'iPad'].filter(Boolean)
  return names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names.at(-1)}` : names[0]
})
</script>

<template>
  <span class="device-only device-inline" :data-devices="devices" :data-label="label"><slot /></span>
</template>
