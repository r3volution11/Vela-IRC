<script setup lang="ts">
// A picture from the home page or the documentation, large (lightbox.ts):
// a modal dialog with the picture as big as the window allows, and the
// same options the page has for it, so two can be compared at full size.
// The arrow keys, the buttons beside the picture and a swipe step through
// the options of one setting (the last one used); F flips back to the
// option before; Escape, Close or a click on the scrim closes it, and the
// focus goes back where it came from. A documentation page's pictures are
// a sequence instead: the same keys, buttons and swipes step through them,
// counted, each named for its section with its caption under it.
//
// The page's picture shows at once, then its large copy when that has
// loaded and decoded; the options either side, and the one F flips to, load
// ahead. It covers the window in a scrim of the page's own background,
// with the options in a row under the picture (Doug C. Hardester's pick,
// round 6).
//
//   <LightboxDialog v-if="gallery" :gallery="gallery" @close="gallery = null" />
import { computed, nextTick, onBeforeUnmount, onMounted, ref, useId, watch } from 'vue'
import { withBase } from 'vitepress'
import FadeImage from './FadeImage.vue'
import { largeFor, largeImages, visibleSrc, type LightboxGallery, type LightboxGroup } from '../lightbox'

const props = defineProps<{ gallery: LightboxGallery }>()
const emit = defineEmits<{ close: [] }>()

const id = useId()
const dialog = ref<HTMLDialogElement>()
const closeButton = ref<HTMLButtonElement>()

const groups = computed(() => props.gallery.groups)
/** The settings shown as options; a sequence is counted instead. */
const choices = computed(() => groups.value.filter((group) => !group.sequence))
const sequence = computed(() => groups.value.find((group) => group.sequence))
const values = computed(() => props.gallery.get())
/** The setting the arrow keys, the step buttons and swipes change. */
const active = ref(groups.value[0]?.id)
const activeGroup = computed(() => groups.value.find((group) => group.id === active.value))

const label = (group: LightboxGroup, option: string) => group.options.find((o) => o.id === option)?.label ?? option
// The options shown, for VoiceOver; or the picture's own caption, shown.
const caption = computed(() =>
  choices.value.length
    ? choices.value.map((group) => label(group, values.value[group.id])).join(' · ')
    : (picture.value.caption ?? picture.value.alt),
)
const title = computed(() => picture.value.title ?? props.gallery.title)
/** "3 of 7" in a sequence. */
const count = computed(() => {
  const group = sequence.value
  if (!group) return ''
  return `${group.options.findIndex((option) => option.id === values.value[group.id]) + 1} of ${group.options.length}`
})

// ── The picture, and its large copy ────────────────────────────────────

type Large = Awaited<ReturnType<typeof largeImages>>
const list = ref<Large>()
largeImages().then((loaded) => (list.value = loaded))

/** What a set of options shows: its large copy once the list is in, else the page's picture. */
function resolve(options: Record<string, string>) {
  const picture = props.gallery.picture(options)
  const src = visibleSrc(picture.src, picture.light)
  const alt = src === picture.light ? (picture.lightAlt ?? picture.alt) : picture.alt
  const big = list.value && largeFor(list.value, src)
  // The size is the picture's as the gallery gives it, whichever copy
  // shows, so the picture never changes size when the large one comes in.
  return { src: big ? `/${big.src}` : src, alt, width: picture.width, height: picture.height, title: picture.title, caption: picture.caption }
}
const picture = computed(() => resolve(values.value))

const preloaded = new Set<string>()
function preload(options: Record<string, string>) {
  const src = withBase(resolve(options).src)
  if (preloaded.has(src)) return
  preloaded.add(src)
  new Image().src = src
}

// ── Stepping and flipping ──────────────────────────────────────────────

/** The options before the last change, for F. */
const previous = ref<Record<string, string>>()
const announcement = ref('')

function neighbour(group: LightboxGroup, delta: number, from = values.value): Record<string, string> {
  const index = group.options.findIndex((option) => option.id === from[group.id])
  const count = group.options.length
  return { ...from, [group.id]: group.options[(index + delta + count * 2) % count].id }
}

/** Shows `next`, remembering what was showing for F. A radio button says what it chose; the rest is announced. */
function apply(next: Record<string, string>, announce: boolean) {
  const now = { ...values.value }
  const changed = groups.value.filter((group) => next[group.id] !== now[group.id])
  if (!changed.length) return
  previous.value = now
  for (const group of changed) props.gallery.set(group.id, next[group.id])
  if (!announce) return
  announcement.value = changed
    .map((group) => (group.sequence ? `${label(group, next[group.id])}, ${count.value}` : `${group.title}: ${label(group, next[group.id])}`))
    .join(', ')
}

function choose(group: LightboxGroup, option: string) {
  active.value = group.id
  apply({ ...values.value, [group.id]: option }, false)
}

function step(delta: number) {
  if (activeGroup.value) apply(neighbour(activeGroup.value, delta), true)
}

/** Back to the options before the last change; before any, the next option. */
const flipTarget = computed(() => {
  const before = previous.value
  if (before && groups.value.some((group) => before[group.id] !== values.value[group.id])) return before
  return activeGroup.value ? neighbour(activeGroup.value, 1) : undefined
})
const flipLabel = computed(() => {
  const target = flipTarget.value
  if (!target) return ''
  return groups.value
    .filter((group) => target[group.id] !== values.value[group.id])
    .map((group) => label(group, target[group.id]))
    .join(' · ')
})
const flip = () => flipTarget.value && apply(flipTarget.value, true)

// The options a step or a flip would show next load ahead.
watch(
  [values, active, list],
  () => {
    if (!list.value) return
    if (activeGroup.value) {
      preload(neighbour(activeGroup.value, 1))
      preload(neighbour(activeGroup.value, -1))
    }
    if (flipTarget.value) preload(flipTarget.value)
  },
  { immediate: true },
)

// ── Keys, clicks and swipes ────────────────────────────────────────────

function onKey(event: KeyboardEvent) {
  if (event.altKey || event.ctrlKey || event.metaKey) return
  const target = event.target as HTMLElement
  // A radio button's arrows already step its own group.
  const radio = target instanceof HTMLInputElement && target.type === 'radio'
  if ((event.key === 'ArrowLeft' || event.key === 'ArrowRight') && !radio) {
    event.preventDefault()
    step(event.key === 'ArrowLeft' ? -1 : 1)
  } else if (event.key.toLowerCase() === 'f' && !event.shiftKey && choices.value.length) {
    event.preventDefault()
    flip()
  }
}

/** A click on the scrim, outside the picture and the controls, closes. */
const SCRIM = '.vela-lightbox__window, .vela-lightbox__header, .vela-lightbox__stage, .vela-lightbox__footer, .vela-lightbox__groups'
function onClick(event: MouseEvent) {
  const target = event.target as HTMLElement
  if (target === dialog.value || target.matches(SCRIM)) emit('close')
}

let swipe: { x: number; y: number } | undefined
function onPointerDown(event: PointerEvent) {
  swipe = event.pointerType === 'touch' && event.isPrimary ? { x: event.clientX, y: event.clientY } : undefined
}
const cancelSwipe = () => (swipe = undefined)
function onPointerUp(event: PointerEvent) {
  if (!swipe) return
  const dx = event.clientX - swipe.x
  const dy = event.clientY - swipe.y
  swipe = undefined
  if (Math.abs(dx) > 50 && Math.abs(dx) > Math.abs(dy) * 1.5) step(dx < 0 ? 1 : -1)
}

// ── Opening and closing ────────────────────────────────────────────────

onMounted(async () => {
  document.documentElement.classList.add('vela-lightbox-open')
  dialog.value?.showModal()
  await nextTick()
  // The chosen option of the first setting, so the arrow keys step it at
  // once (and VoiceOver says which it is); the Close button with no options.
  const radio = dialog.value?.querySelector<HTMLInputElement>('input[type="radio"]:checked')
  ;(radio ?? closeButton.value)?.focus()
})

onBeforeUnmount(() => {
  dialog.value?.close()
  document.documentElement.classList.remove('vela-lightbox-open')
  props.gallery.opener?.focus({ preventScroll: true })
})
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialog"
      class="vela-lightbox"
      :aria-labelledby="`${id}-title`"
      :aria-describedby="groups.length || picture.caption ? `${id}-caption` : undefined"
      @cancel.prevent="emit('close')"
      @close="emit('close')"
      @click="onClick"
      @keydown="onKey"
    >
      <div class="vela-lightbox__window">
        <header class="vela-lightbox__header">
          <h2 :id="`${id}-title`" class="vela-lightbox__title">{{ title }}</h2>
          <p v-if="activeGroup" class="vela-lightbox__keys" aria-hidden="true">
            <kbd>←</kbd><kbd>→</kbd> {{ activeGroup.title }}<span class="vela-lightbox__dot">·</span><kbd>Esc</kbd> Close
          </p>
          <button ref="closeButton" type="button" class="vela-lightbox__close" @click="emit('close')">
            <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M4 4l8 8M12 4l-8 8" /></svg>
            <span>Close</span>
          </button>
        </header>

        <div class="vela-lightbox__stage">
          <div
            class="vela-lightbox__frame"
            :style="{ '--ratio': picture.width / picture.height, '--largest': `${picture.width * 1.5}px` }"
            @pointerdown="onPointerDown"
            @pointerup="onPointerUp"
            @pointercancel="cancelSwipe"
          >
            <FadeImage :src="picture.src" :alt="picture.alt" :width="picture.width" :height="picture.height" />
          </div>
          <template v-if="activeGroup">
            <button
              type="button"
              class="vela-lightbox__step vela-lightbox__step--previous"
              :aria-label="`Previous ${activeGroup.title}`"
              :title="`Previous ${activeGroup.title}`"
              @click="step(-1)"
            >
              <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M10 3 5 8l5 5" /></svg>
            </button>
            <button
              type="button"
              class="vela-lightbox__step vela-lightbox__step--next"
              :aria-label="`Next ${activeGroup.title}`"
              :title="`Next ${activeGroup.title}`"
              @click="step(1)"
            >
              <svg viewBox="0 0 16 16" aria-hidden="true"><path d="m6 3 5 5-5 5" /></svg>
            </button>
          </template>
        </div>

        <footer class="vela-lightbox__footer">
          <p v-if="sequence" class="vela-lightbox__count">{{ count }}</p>
          <p :id="`${id}-caption`" class="vela-lightbox__caption" :class="{ 'vela-lightbox__caption--options': choices.length }">{{ caption }}</p>
          <div v-if="choices.length" class="vela-lightbox__groups">
            <div
              v-for="group in choices"
              :key="group.id"
              role="radiogroup"
              :aria-labelledby="`${id}-${group.id}`"
              class="vela-lightbox__group"
              :class="{ 'vela-lightbox__group--active': group.id === active && choices.length > 1 }"
            >
              <span :id="`${id}-${group.id}`" class="vela-lightbox__legend">{{ group.title }}</span>
              <div class="vela-lightbox__chips">
                <label v-for="option in group.options" :key="option.id" class="vela-lightbox__chip">
                  <input
                    type="radio"
                    :name="`${id}-${group.id}`"
                    :value="option.id"
                    :checked="values[group.id] === option.id"
                    @change="choose(group, option.id)"
                    @focus="active = group.id"
                  />
                  <span v-if="option.colors" class="theme-palette" aria-hidden="true">
                    <span v-for="color in option.colors" :key="color" :style="{ background: color }" />
                  </span>
                  <span>{{ option.label }}</span>
                </label>
              </div>
            </div>
            <button type="button" class="vela-lightbox__flip" aria-keyshortcuts="F" @click="flip">
              Flip to {{ flipLabel }} <kbd aria-hidden="true">F</kbd>
            </button>
          </div>
        </footer>
      </div>
      <p class="visually-hidden" aria-live="polite">{{ announcement }}</p>
    </dialog>
  </Teleport>
</template>
