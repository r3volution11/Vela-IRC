<script setup lang="ts">
// The home page's layouts section: pick a window layout, a message style, a
// density and a theme and see Vela set up that way, then "Make It Yours"
// cards that each change one setting on top. Every picture is a real
// screenshot from scripts/screenshots.sh. The choices come from Presets.swift
// (_generated/presets.json); the themes and the cards from
// layoutShowcase.json.
//
// The big picture and each card open large (Lightbox.vue), with the same
// choices, so two can be compared at full size; the lightbox changes the
// page's picks, so the page shows what it showed last.
//
//   <LayoutShowcase eyebrow="…" title="…" link="/guide/presets" linkText="…">
//   Markdown introduction…
//   </LayoutShowcase>
import { computed, nextTick, onBeforeUnmount, reactive, ref, shallowRef, watch } from 'vue'
import { useData, withBase } from 'vitepress'
import FadeImage from './FadeImage.vue'
import ZoomTrigger from './ZoomTrigger.vue'
import { LightboxDialog, type LightboxGallery, type LightboxGroup } from '../lightbox'
import showcase from '../layoutShowcase.json'
import presets from '../../../_generated/presets.json'
import themeSwatches from '../../../_generated/theme-swatches.json'

defineProps<{
  eyebrow?: string
  title: string
  link?: string
  linkText?: string
}>()

const { isDark } = useData()

// ── The three preset rows ──────────────────────────────────────────────

type Choice = (typeof presets)[number]
const rows = [
  { axis: 'windowLayout', title: 'Window Layout', choices: presets.filter((c) => c.axis === 'windowLayout') },
  // Custom's shots show its first format, Name Above, as a new install has it.
  { axis: 'messageStyle', title: 'Message Style', choices: presets.filter((c) => c.axis === 'messageStyle') },
] as const
const densities = presets.filter((c) => c.axis === 'density')

// Vela's defaults, as on a new install.
const picks = reactive<Record<string, string>>({ windowLayout: 'sidebar', messageStyle: 'modern', density: 'standard' })
const chosen = (axis: string): Choice => presets.find((c) => c.axis === axis && c.id === picks[axis])!

// ── Themes ─────────────────────────────────────────────────────────────

type Swatch = { name: string; type: string; colors: string[] }
const swatches = themeSwatches as Record<string, Swatch>
const themes = showcase.themes.map((id) => ({ id, ...swatches[id] }))
const { dark: darkTheme, light: lightTheme } = showcase.defaultThemes

/** A theme the visitor picked; until then, pictures follow the site's dark or light mode. */
const picked = ref<string | null>(null)
const theme = computed(() => picked.value ?? (isDark.value ? darkTheme : lightTheme))
const themeName = (id: string) => swatches[id].name

/** Props for a FadeImage of `path`, in the picked theme or in both default ones. */
function pictures(path: (theme: string) => string, alt: (themeName: string) => string) {
  if (picked.value) return { src: path(picked.value), alt: alt(themeName(picked.value)) }
  return {
    src: path(darkTheme),
    alt: alt(themeName(darkTheme)),
    light: path(lightTheme),
    lightAlt: alt(themeName(lightTheme)),
  }
}

const preloaded = new Set<string>()
/** Starts loading a picture a pick would show, so it's ready by the click. */
function preloadSrc(path: string) {
  const src = withBase(path)
  if (preloaded.has(src)) return
  preloaded.add(src)
  new Image().src = src
}
const preload = (path: (theme: string) => string) => preloadSrc(path(theme.value))

// ── The big picture ────────────────────────────────────────────────────

const shot = (theme: string, layout = picks.windowLayout, style = picks.messageStyle, density = picks.density) =>
  `/screenshots/layouts/${theme}-${layout}-${style}-${density}.webp`
const preloadPick = (axis: string, id: string) =>
  preload((t) => shot(t, ...(['windowLayout', 'messageStyle', 'density'].map((a) => (a === axis ? id : picks[a])) as [string, string, string])))

const stage = computed(() =>
  pictures(
    (t) => shot(t),
    (name) =>
      `Vela with the ${chosen('windowLayout').name} layout, ${chosen('messageStyle').name} messages and ${chosen('density').name} density, in the ${name} theme`,
  ),
)

/** What the three picks write to settings.json, one [key, JSON value] per line. */
const settingsLines = computed(() =>
  ['windowLayout', 'messageStyle', 'density'].flatMap((axis) => Object.entries(chosen(axis).values)),
)

// ── Theme menu (a listbox) ─────────────────────────────────────────────

const menuOpen = ref(false)
const activeIndex = ref(0)
const menuRoot = ref<HTMLElement>()
const menuButton = ref<HTMLButtonElement>()
const menuList = ref<HTMLUListElement>()

function openMenu() {
  activeIndex.value = Math.max(0, themes.findIndex((t) => t.id === theme.value))
  menuOpen.value = true
  nextTick(() => menuList.value?.focus())
}

function closeMenu(focusButton: boolean) {
  menuOpen.value = false
  if (focusButton) menuButton.value?.focus()
}

function chooseTheme(id: string) {
  picked.value = id
  closeMenu(true)
}

function onButtonKey(event: KeyboardEvent) {
  if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
    event.preventDefault()
    openMenu()
  }
}

function onListKey(event: KeyboardEvent) {
  const last = themes.length - 1
  const move: Record<string, () => number> = {
    ArrowDown: () => Math.min(last, activeIndex.value + 1),
    ArrowUp: () => Math.max(0, activeIndex.value - 1),
    Home: () => 0,
    End: () => last,
  }
  if (move[event.key]) {
    event.preventDefault()
    activeIndex.value = move[event.key]()
  } else if (event.key === 'Enter' || event.key === ' ') {
    event.preventDefault()
    chooseTheme(themes[activeIndex.value].id)
  } else if (event.key === 'Escape') {
    event.preventDefault()
    closeMenu(true)
  } else if (event.key === 'Tab') {
    closeMenu(false)
  } else if (event.key.length === 1) {
    // Type-ahead: the next theme starting with that letter.
    const letter = event.key.toLowerCase()
    const order = themes.map((_, i) => (activeIndex.value + 1 + i) % themes.length)
    const match = order.find((i) => themes[i].name.toLowerCase().startsWith(letter))
    if (match !== undefined) activeIndex.value = match
  }
}

// Arrowing through the themes loads each one's picture ahead of the pick.
watch(activeIndex, (index) => menuOpen.value && preloadSrc(shot(themes[index].id)))

function onListBlur(event: FocusEvent) {
  if (!menuRoot.value?.contains(event.relatedTarget as Node)) closeMenu(false)
}

function onPointerDown(event: PointerEvent) {
  if (menuOpen.value && !menuRoot.value?.contains(event.target as Node)) closeMenu(false)
}
watch(menuOpen, (open) => {
  if (open) document.addEventListener('pointerdown', onPointerDown)
  else document.removeEventListener('pointerdown', onPointerDown)
})
onBeforeUnmount(() => document.removeEventListener('pointerdown', onPointerDown))

// ── Make It Yours ──────────────────────────────────────────────────────

const tweaks = showcase.tweaks
const tweakPicks = reactive<Record<string, string>>(Object.fromEntries(tweaks.map((t) => [t.id, t.default])))
const tweakShot = (tweak: string, option: string) => (theme: string) => `/screenshots/tweaks/${theme}-${tweak}-${option}.webp`
const tweakAlt = (tweak: (typeof tweaks)[number], optionId: string) => (name: string) =>
  `${tweak.title}, ${tweak.options.find((o) => o.id === optionId)!.label}: a small Vela window in the ${name} theme`
const tweakPictures = (tweak: (typeof tweaks)[number]) =>
  pictures(tweakShot(tweak.id, tweakPicks[tweak.id]), tweakAlt(tweak, tweakPicks[tweak.id]))

// ── Large (Lightbox.vue) ───────────────────────────────────────────────

const lightbox = shallowRef<LightboxGallery | null>(null)
const themeGroup: LightboxGroup = {
  id: 'theme',
  title: 'Theme',
  options: themes.map((t) => ({ id: t.id, label: t.name, colors: t.colors })),
}
const setTheme = (id: string) => (picked.value = id)
const choiceGroup = (axis: string, title: string): LightboxGroup => ({
  id: axis,
  title,
  options: presets.filter((c) => c.axis === axis).map((c) => ({ id: c.id, label: c.name })),
})

function openStage(opener: HTMLElement) {
  lightbox.value = {
    title: 'Layouts & Presets',
    groups: [...rows.map((row) => choiceGroup(row.axis, row.title)), choiceGroup('density', 'Density'), themeGroup],
    get: () => ({ windowLayout: picks.windowLayout, messageStyle: picks.messageStyle, density: picks.density, theme: theme.value }),
    set: (group, option) => (group === 'theme' ? setTheme(option) : (picks[group] = option)),
    picture: (v) => {
      const name = (axis: string) => presets.find((c) => c.axis === axis && c.id === v[axis])!.name
      return {
        src: shot(v.theme, v.windowLayout, v.messageStyle, v.density),
        alt: `Vela with the ${name('windowLayout')} layout, ${name('messageStyle')} messages and ${name('density')} density, in the ${themeName(v.theme)} theme`,
        // A 1280 × 832-point window (scripts/screenshots.sh).
        width: 1280,
        height: 832,
      }
    },
    opener,
  }
}

function openTweak(tweak: (typeof tweaks)[number], opener: HTMLElement) {
  lightbox.value = {
    title: tweak.title,
    groups: [{ id: tweak.id, title: tweak.title, options: tweak.options.map((o) => ({ id: o.id, label: o.label })) }, themeGroup],
    get: () => ({ [tweak.id]: tweakPicks[tweak.id], theme: theme.value }),
    set: (group, option) => (group === 'theme' ? setTheme(option) : (tweakPicks[tweak.id] = option)),
    picture: (v) => ({
      src: tweakShot(tweak.id, v[tweak.id])(v.theme),
      alt: tweakAlt(tweak, v[tweak.id])(themeName(v.theme)),
      // A 640 × 452-point window.
      width: 640,
      height: 452,
    }),
    opener,
  }
}
</script>

<template>
  <section id="layouts" class="layout-showcase">
    <header class="layout-showcase__header">
      <div>
        <p v-if="eyebrow" class="showcase-row__eyebrow">{{ eyebrow }}</p>
        <h2 class="showcase-row__title">{{ title }}</h2>
        <a v-if="link" class="showcase-row__link" :href="withBase(link)">{{ linkText || 'Learn more' }} <span aria-hidden="true">→</span></a>
      </div>
      <div class="showcase-row__body"><slot /></div>
    </header>

    <div class="layout-explorer">
      <FadeImage class="layout-explorer__stage" v-bind="stage" :width="1600" :height="1040">
        <ZoomTrigger label="Layouts & Presets" @open="openStage" />
      </FadeImage>

      <p class="layout-explorer__caption" aria-live="polite">
        <strong>{{ chosen('windowLayout').name }}:</strong> {{ chosen('windowLayout').summary }}
        <strong>{{ chosen('messageStyle').name }}:</strong> {{ chosen('messageStyle').summary }}
      </p>

      <div class="layout-explorer__controls">
        <fieldset v-for="row in rows" :key="row.axis" class="layout-picker">
          <legend class="layout-picker__legend">{{ row.title }}</legend>
          <label
            v-for="choice in row.choices"
            :key="choice.id"
            class="layout-picker__option"
            @pointerenter="preloadPick(row.axis, choice.id)"
          >
            <input
              v-model="picks[row.axis]"
              type="radio"
              :name="`layout-showcase-${row.axis}`"
              :value="choice.id"
              @focus="preloadPick(row.axis, choice.id)"
            />
            <svg class="layout-picker__icon" viewBox="0 0 22 16" aria-hidden="true">
              <rect x="1" y="1" width="20" height="14" rx="3" class="frame" />
              <template v-if="choice.id === 'sidebar'">
                <path d="M4 1.5h3.5v13H4A2.5 2.5 0 0 1 1.5 12V4A2.5 2.5 0 0 1 4 1.5Z" class="fill" />
                <path d="M10 5h8M10 8h6M10 11h7" class="line" />
              </template>
              <template v-else-if="choice.id === 'tabsOnTop'">
                <path d="M4 4.5h4M10 4.5h4M4 7.5h3M9 7.5h3M14 7.5h3" class="line" />
                <path d="M4 11.5h12" class="line faint" />
              </template>
              <template v-else-if="choice.id === 'tabsInTitleBar'">
                <circle cx="4" cy="4" r="0.9" class="dot" />
                <path d="M7.5 4h3M12.5 4h3" class="line" />
                <path d="M4 8.5h13M4 11.5h9" class="line faint" />
              </template>
              <template v-else-if="choice.id === 'focus'">
                <path d="M6 5.5h10M6 8.5h8M6 11.5h9" class="line" />
              </template>
              <template v-else-if="choice.id === 'modern'">
                <path d="M4 4.5h4" class="line accent" />
                <path d="M4 7.5h12M4 10.5h9" class="line" />
              </template>
              <template v-else-if="choice.id === 'classic'">
                <path d="M4 5h2M4 8h2M4 11h2" class="line faint" />
                <path d="M8 5h9M8 8h7M8 11h8" class="line" />
              </template>
              <template v-else-if="choice.id === 'columns'">
                <path d="M6 5h2M5 8h3M7 11h1" class="line accent" />
                <path d="M10 5h7M10 8h6M10 11h7" class="line" />
              </template>
              <template v-else-if="choice.id === 'custom'">
                <!-- Curly braces, the symbol the app uses for Custom's formats. -->
                <path d="M8 4.5h-.8c-.8 0-1.2.4-1.2 1.2v.9c0 .7-.3 1.1-1 1.4.7.3 1 .7 1 1.4v.9c0 .8.4 1.2 1.2 1.2H8M14 4.5h.8c.8 0 1.2.4 1.2 1.2v.9c0 .7.3 1.1 1 1.4-.7.3-1 .7-1 1.4v.9c0 .8-.4 1.2-1.2 1.2H14" class="line" />
                <path d="M9.8 8h2.4" class="line accent" />
              </template>
            </svg>
            <span>{{ choice.name }}</span>
          </label>
        </fieldset>

        <fieldset class="layout-picker">
          <legend class="layout-picker__legend">Density</legend>
          <div class="layout-segmented">
            <label
              v-for="choice in densities"
              :key="choice.id"
              class="layout-segmented__option"
              :title="choice.summary"
              @pointerenter="preloadPick('density', choice.id)"
            >
              <input
                v-model="picks.density"
                type="radio"
                name="layout-showcase-density"
                :value="choice.id"
                @focus="preloadPick('density', choice.id)"
              />
              <span>{{ choice.name }}</span>
            </label>
          </div>
        </fieldset>

        <div ref="menuRoot" class="layout-picker theme-menu">
          <span id="layout-showcase-theme-label" class="layout-picker__legend">Theme</span>
          <button
            ref="menuButton"
            type="button"
            class="theme-menu__button"
            aria-haspopup="listbox"
            :aria-expanded="String(menuOpen)"
            aria-labelledby="layout-showcase-theme-label layout-showcase-theme-button"
            id="layout-showcase-theme-button"
            @click="menuOpen ? closeMenu(true) : openMenu()"
            @keydown="onButtonKey"
          >
            <template v-if="picked">
              <span class="theme-palette" aria-hidden="true">
                <span v-for="color in swatches[picked].colors" :key="color" :style="{ background: color }" />
              </span>
              <span class="theme-menu__name">{{ themeName(picked) }}</span>
            </template>
            <template v-else>
              <span v-for="(id, mode) in { dark: darkTheme, light: lightTheme }" :key="id" class="theme-menu__current" :class="`${mode}-only`">
                <span class="theme-palette" aria-hidden="true">
                  <span v-for="color in swatches[id].colors" :key="color" :style="{ background: color }" />
                </span>
                <span class="theme-menu__name">{{ themeName(id) }}</span>
              </span>
            </template>
            <svg class="theme-menu__chevron" viewBox="0 0 12 12" aria-hidden="true"><path d="M3 4.5 6 7.5l3-3" /></svg>
          </button>
          <ul
            v-if="menuOpen"
            ref="menuList"
            class="theme-menu__list"
            role="listbox"
            tabindex="-1"
            aria-labelledby="layout-showcase-theme-label"
            :aria-activedescendant="`layout-showcase-theme-${themes[activeIndex].id}`"
            @keydown="onListKey"
            @blur="onListBlur"
          >
            <li
              v-for="(item, index) in themes"
              :id="`layout-showcase-theme-${item.id}`"
              :key="item.id"
              role="option"
              class="theme-menu__option"
              :class="{ 'theme-menu__option--active': index === activeIndex }"
              :aria-selected="String(item.id === theme)"
              @pointerenter="activeIndex = index"
              @click="chooseTheme(item.id)"
            >
              <span class="theme-palette" aria-hidden="true">
                <span v-for="color in item.colors" :key="color" :style="{ background: color }" />
              </span>
              <span class="theme-menu__name">{{ item.name }}</span>
              <svg v-if="item.id === theme" class="theme-menu__check" viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 6.5 5 9l4.5-6" /></svg>
            </li>
          </ul>
        </div>

        <details class="layout-explorer__json">
          <summary>In settings.json</summary>
          <pre><code><span class="json-line punct">{</span><span
            v-for="([key, value], index) in settingsLines"
            :key="key"
            class="json-line json-line--inner"
          ><span class="key">"{{ key }}"</span><span class="punct">:&nbsp;</span><span class="value">{{ value }}</span><span class="punct">{{ index < settingsLines.length - 1 ? ',' : '' }}</span></span><span class="json-line punct">}</span></code></pre>
          <p>Presets write these for you; a value that matches Vela's default is left out.</p>
        </details>
      </div>
    </div>

    <div class="tweaks">
      <h3 class="tweaks__title">Make It Yours</h3>
      <p class="tweaks__intro">
        A preset is where you start. Change any part of it afterwards in <strong>Settings → Layout</strong> and
        <strong>Messages</strong>, from the <strong>View</strong> menu, or in the searchable, VS Code-style
        <a :href="withBase('/customize/settings-editor')">settings editor</a>.
      </p>
      <div class="tweaks__grid">
        <article v-for="tweak in tweaks" :key="tweak.id" class="tweak-card">
          <FadeImage class="tweak-card__shot" v-bind="tweakPictures(tweak)" :width="720" :height="504">
            <ZoomTrigger :label="tweak.title" @open="(opener) => openTweak(tweak, opener)" />
          </FadeImage>
          <h4 class="tweak-card__title">{{ tweak.title }}</h4>
          <p class="tweak-card__text">
            {{ tweak.text }}
            <template v-for="shortcut in tweak.shortcuts ?? []" :key="shortcut"> <kbd>{{ shortcut }}</kbd></template>
          </p>
          <fieldset class="layout-segmented tweak-card__options">
            <legend class="visually-hidden">{{ tweak.title }}</legend>
            <label
              v-for="option in tweak.options"
              :key="option.id"
              class="layout-segmented__option"
              @pointerenter="preload(tweakShot(tweak.id, option.id))"
            >
              <input
                v-model="tweakPicks[tweak.id]"
                type="radio"
                :name="`layout-showcase-${tweak.id}`"
                :value="option.id"
                @focus="preload(tweakShot(tweak.id, option.id))"
              />
              <span>{{ option.label }}</span>
            </label>
          </fieldset>
          <a class="tweak-card__key" :href="withBase(`/reference/settings#${tweak.key}`)"><code>{{ tweak.key }}</code></a>
        </article>
      </div>
    </div>

    <LightboxDialog v-if="lightbox" :gallery="lightbox" @close="lightbox = null" />
  </section>
</template>
