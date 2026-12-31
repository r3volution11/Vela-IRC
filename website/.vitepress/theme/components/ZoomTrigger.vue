<script setup lang="ts">
// A button over a picture that opens it large (Lightbox.vue). It covers the
// picture, so a click or tap anywhere on it opens the lightbox, and shows
// a small expand badge in the corner on hover and keyboard focus (always on
// touch screens, which have no hover). Its parent is the positioned box it
// covers.
//
//   <ZoomTrigger :label="`Tab Corners`" @open="(opener) => …" />
defineProps<{
  /** What opens, for VoiceOver: "View Larger: <label>", or just "View Larger". */
  label?: string
}>()

const emit = defineEmits<{ open: [opener: HTMLElement] }>()
</script>

<template>
  <button
    type="button"
    class="zoom-trigger"
    :aria-label="label ? `View Larger: ${label}` : 'View Larger'"
    title="View Larger"
    aria-haspopup="dialog"
    @click="emit('open', $event.currentTarget as HTMLElement)"
  >
    <span class="zoom-trigger__badge" aria-hidden="true">
      <svg viewBox="0 0 16 16"><path d="M9.5 2.5h4v4M13.5 2.5 9 7M6.5 13.5h-4v-4M2.5 13.5 7 9" /></svg>
    </span>
  </button>
</template>
