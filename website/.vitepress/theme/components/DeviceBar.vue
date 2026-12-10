<script setup lang="ts">
// Above a guide page's title (the doc-before slot), from the page's
// frontmatter (devices.mts):
//
// - `devices: [mac]`: the page is about some devices only. It shows their
//   badge, and visitors on other devices get a note, pointing to
//   `deviceAlternative: { text, link }` when the page has one.
// - Device blocks in the page: "Showing Steps For", with the switch.
import { computed } from 'vue'
import { useData, withBase } from 'vitepress'
import DeviceSwitch from './DeviceSwitch.vue'

const { frontmatter } = useData()

const ALL = ['mac', 'iphone', 'ipad'] as const
const NAME = { mac: 'Mac', iphone: 'iPhone', ipad: 'iPad' } as const
const PHRASE = { mac: 'the Mac', iphone: 'iPhone', ipad: 'iPad' } as const

const pageDevices = computed(() => {
  const devices = frontmatter.value.devices
  if (!Array.isArray(devices)) return []
  const words = devices.flatMap((word: string) => (word === 'touch' ? ['iphone', 'ipad'] : [word]))
  return ALL.filter((device) => words.includes(device))
})
const otherDevices = computed(() => ALL.filter((device) => !pageDevices.value.includes(device)))
const join = (names: string[]) => (names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names.at(-1)}` : names[0])
const badge = computed(() => pageDevices.value.map((device) => NAME[device]).join(' & '))
const about = computed(() => join(pageDevices.value.map((device) => PHRASE[device])))
const elsewhere = computed(() => join(otherDevices.value.map((device) => PHRASE[device])))
const alternative = computed(() => {
  const alt = frontmatter.value.deviceAlternative
  return alt && typeof alt.text === 'string' && typeof alt.link === 'string' ? alt : undefined
})
const hasBlocks = computed(() => frontmatter.value.deviceBlocks === true)
</script>

<template>
  <div v-if="pageDevices.length || hasBlocks" class="device-bar">
    <div class="device-bar-row">
      <span v-if="pageDevices.length" class="device-badge device-badge-page">{{ badge }}</span>
      <div v-if="hasBlocks" class="device-bar-switch">
        <!-- The group carries the same name for VoiceOver; this is its visible label. -->
        <span class="device-bar-label" aria-hidden="true">Showing Steps For</span>
        <DeviceSwitch label="Showing Steps For" />
      </div>
    </div>
    <p v-if="pageDevices.length && otherDevices.length" class="device-only device-note" :data-devices="otherDevices.join(' ')">
      This page is about Vela on {{ about }}.
      <template v-if="alternative">
        On {{ elsewhere }}, see <a :href="withBase(alternative.link)">{{ alternative.text }}</a>.
      </template>
    </p>
  </div>
</template>
