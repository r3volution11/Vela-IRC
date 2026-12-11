<script setup lang="ts">
// Above a guide page's title (the doc-before slot), from the page's
// frontmatter and content (devices.mts, deviceRules.ts):
//
// - Showing Steps For, with the switch, on every page with anything that
//   changes with the device: device blocks, <Device> words, <Screenshot>,
//   <DeviceVideo>, or `devices:` frontmatter. Devices the page doesn't
//   cover are in the switch too, off, saying why.
// - A page about some devices (`devices: [mac]`) gets their tag, and a
//   note for visitors on the others, pointing to its `alternatives` (or
//   `alternative`): "This page is about the Mac. On iPhone, see Siri &
//   Shortcuts." CSS shows the note for the visitor's device (<html
//   data-device>), or every device's when it isn't known, so it's right
//   before any script runs.
import { computed, useId } from 'vue'
import { useData, withBase } from 'vitepress'
import DeviceSwitch from './DeviceSwitch.vue'
import { DEVICES, deviceBadge, pageCoverage, pageNotes, type Coverage } from '../deviceRules'

const { frontmatter, page } = useData()
const labelId = useId()

const coverage = computed<Coverage>(() => {
  try {
    return pageCoverage(frontmatter.value, page.value.relativePath)
  } catch {
    // The build has already failed on it (config.mts); show every device meanwhile.
    return { devices: [...DEVICES], missing: [], alternatives: {} }
  }
})
const partial = computed(() => coverage.value.missing.length > 0)
const shown = computed(() => partial.value || frontmatter.value.deviceContent === true)
const notes = computed(() => pageNotes(coverage.value))
</script>

<template>
  <div v-if="shown" class="device-bar">
    <div class="device-bar-row">
      <span v-if="partial" class="device-badge device-badge-page">{{ deviceBadge(coverage.devices) }}</span>
      <div class="device-bar-switch">
        <span :id="labelId" class="device-bar-label">Showing Steps For</span>
        <DeviceSwitch :coverage="coverage" :title="page.title" :labelledby="labelId" />
      </div>
    </div>
    <p v-for="note in notes" :key="note.for" class="device-note" :data-for="note.for">
      {{ note.about }}
      <template v-for="link in note.links" :key="link.lead">
        {{ link.lead }} <a :href="withBase(link.alternative.link)">{{ link.alternative.text }}</a>.
      </template>
    </p>
  </div>
</template>
