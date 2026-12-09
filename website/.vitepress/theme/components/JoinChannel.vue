<script setup lang="ts">
// The join page (/join/): what a channel link shows anyone without Vela, and
// anyone who opens one in a browser. It reads the link in the browser and
// sends it nowhere; the rules are in ../joinLink.ts.
//
//   <JoinChannel>
//   Markdown about channel links, shown without a link or with a broken one
//   </JoinChannel>
//
// Privacy, for the analytics in ../analytics.ts:
// - The link's values are only ever text (no v-html), and never go in the
//   page's title, which analytics reads.
// - The links that hold the server or channel (Open in Vela, the ircs://
//   link, the network's website) stop their clicks from reaching the
//   document, where Google's tag would count them as outbound clicks with
//   their address. analytics.ts listens earlier (capture), and counts Open
//   in Vela without it.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { withBase } from 'vitepress'
import knownNetworks from '../../../_generated/known-networks.json'
import { DEFAULT_PORT, parseJoinLink, type JoinProblem, type JoinResult, type KnownNetwork } from '../joinLink'

const networks = knownNetworks as KnownNetwork[]

// Until mounted, this is what the page was built with (no link), so
// hydration matches; the head script in join/index.md keeps it hidden.
const result = ref<JoinResult>({ kind: 'none' })
const ready = ref(false)

const link = computed(() => (result.value.kind === 'link' ? result.value.link : null))
const problems = computed(() => (result.value.kind === 'invalid' ? result.value.problems : []))

const PROBLEMS: Record<JoinProblem, string> = {
  'server-missing': "It doesn't say which server the channel is on.",
  'server-invalid': "Its server isn't an address Vela can connect to: a name such as irc.libera.chat, or an IPv4 address.",
  'port-invalid': "Its port isn't a number from 1 to 65535.",
  'channel-missing': "It doesn't say which channel to join.",
  'channel-invalid': "Its channel isn't a name IRC allows: it has a space, a comma or another character channels can't have, or it's too long.",
  repeated: "It names more than one server or channel.",
  unreadable: "Part of it can't be read: a % sign that isn't followed by a code, or a code that isn't text.",
}

function read(): void {
  result.value = parseJoinLink(location.search, location.hash, networks)
}

onMounted(() => {
  read()
  ready.value = true
  document.documentElement.classList.remove('join-link-pending')
  window.addEventListener('popstate', read)
  window.addEventListener('hashchange', read)
})

onBeforeUnmount(() => {
  window.removeEventListener('popstate', read)
  window.removeEventListener('hashchange', read)
  clearTimeout(copiedTimer)
})

// ── Copy buttons ──────────────────────────────────────────────────────

type Field = 'link' | 'server' | 'port' | 'channel'
const FIELD_NAMES: Record<Field, string> = { link: 'Link', server: 'Server', port: 'Port', channel: 'Channel' }

const copied = ref<Field | null>(null)
const announcement = ref('')
let copiedTimer: ReturnType<typeof setTimeout> | undefined
const values: Partial<Record<Field, HTMLElement | null>> = {}

function valueOf(field: Field): string {
  const current = link.value
  if (!current) return ''
  if (field === 'link') return current.ircURL
  if (field === 'server') return current.host
  if (field === 'port') return String(current.port)
  return current.channel
}

/** Selects the value on the page, so the keyboard's Copy can take it. */
function selectValue(field: Field): void {
  const element = values[field]
  const selection = window.getSelection()
  if (!element || !selection) return
  const range = document.createRange()
  range.selectNodeContents(element)
  selection.removeAllRanges()
  selection.addRange(range)
}

async function copy(field: Field): Promise<void> {
  const value = valueOf(field)
  if (!value) return
  clearTimeout(copiedTimer)
  try {
    await navigator.clipboard.writeText(value)
    copied.value = field
    announcement.value = `${FIELD_NAMES[field]} copied`
  } catch {
    // No clipboard here (an older browser, or it was refused): select it instead.
    selectValue(field)
    copied.value = null
    announcement.value = `${FIELD_NAMES[field]} selected. Press Command-C or Control-C to copy it.`
  }
  copiedTimer = setTimeout(() => {
    copied.value = null
  }, 2000)
}

const setValue = (field: Field) => (element: unknown) => {
  values[field] = element as HTMLElement | null
}
</script>

<template>
  <div class="join-page" :class="{ 'is-ready': ready }">
    <img class="join-page__icon" :src="withBase('/vela-icon.webp')" alt="" width="88" height="88" />

    <div class="join-page__content">
      <!-- A channel link -->
      <template v-if="link">
        <header class="join-hero">
          <p class="join-hero__eyebrow">Channel Link</p>
          <h1 class="join-hero__title">
            Join <bdi class="join-hero__channel">{{ link.channel }}</bdi> on
            <bdi>{{ link.network ? link.network.name : link.host }}</bdi>
          </h1>
          <p class="join-hero__where">
            <template v-if="link.network">
              On <bdi>{{ link.host }}</bdi>, port {{ link.port }}, secured with TLS.
              <a :href="link.network.website" class="join-hero__website" @click.stop @auxclick.stop>
                About {{ link.network.name }}
              </a>
            </template>
            <template v-else>Port {{ link.port }}, secured with TLS.</template>
          </p>
          <p v-if="!link.network" class="join-note" role="note">
            <span class="join-note__icon" aria-hidden="true">!</span>
            <span>
              <strong>Vela doesn't know this server.</strong>
              Join only if you trust whoever shared the link.
            </span>
          </p>
        </header>

        <div class="join-actions">
          <a class="join-button join-button--brand no-icon" :href="link.velaURL" @click.stop @auxclick.stop>Open in Vela</a>
          <a class="join-button join-button--alt" :href="withBase('/guide/install')">Get Vela</a>
        </div>
        <p class="join-hint">
          Open in Vela needs Vela on this device. Get Vela free for Mac, iPhone and iPad.
        </p>

        <section class="join-other" aria-labelledby="join-other-title">
          <h2 id="join-other-title" class="join-other__title">Use Another IRC Client</h2>
          <p class="join-other__intro">Open the link in your IRC client, or connect to these:</p>
          <dl class="join-details">
            <div class="join-detail">
              <dt>Link</dt>
              <dd>
                <a :ref="setValue('link')" class="join-detail__value join-detail__link no-icon" :href="link.ircURL" @click.stop @auxclick.stop>
                  {{ link.ircURL }}
                </a>
              </dd>
              <dd class="join-detail__action">
                <button type="button" class="join-copy" @click="copy('link')">
                  {{ copied === 'link' ? 'Copied' : 'Copy' }}<span class="visually-hidden"> Link</span>
                </button>
              </dd>
            </div>
            <div class="join-detail">
              <dt>Server</dt>
              <dd><code :ref="setValue('server')" class="join-detail__value">{{ link.host }}</code></dd>
              <dd class="join-detail__action">
                <button type="button" class="join-copy" @click="copy('server')">
                  {{ copied === 'server' ? 'Copied' : 'Copy' }}<span class="visually-hidden"> Server</span>
                </button>
              </dd>
            </div>
            <div class="join-detail">
              <dt>Port</dt>
              <dd>
                <code :ref="setValue('port')" class="join-detail__value">{{ link.port }}</code>
                <span class="join-detail__tls">TLS</span>
              </dd>
              <dd class="join-detail__action">
                <button type="button" class="join-copy" @click="copy('port')">
                  {{ copied === 'port' ? 'Copied' : 'Copy' }}<span class="visually-hidden"> Port</span>
                </button>
              </dd>
            </div>
            <div class="join-detail">
              <dt>Channel</dt>
              <dd><code :ref="setValue('channel')" class="join-detail__value">{{ link.channel }}</code></dd>
              <dd class="join-detail__action">
                <button type="button" class="join-copy" @click="copy('channel')">
                  {{ copied === 'channel' ? 'Copied' : 'Copy' }}<span class="visually-hidden"> Channel</span>
                </button>
              </dd>
            </div>
          </dl>
          <p class="join-other__note">
            Turn on TLS (SSL) in your client's settings for the server: Vela always connects with it, on port
            {{ link.port === DEFAULT_PORT ? `${DEFAULT_PORT}, the usual one` : link.port }}.
            <template v-if="link.network?.selfSigned">
              {{ link.network.name }}'s servers use certificates they sign themselves, so your client may ask you to
              accept one.
            </template>
          </p>
          <p class="visually-hidden" aria-live="polite">{{ announcement }}</p>
        </section>

        <p class="join-privacy">
          This page read the link in your browser and sent it nowhere.
          <a :href="withBase('/help/privacy#channel-links')">Privacy</a>
        </p>
      </template>

      <!-- No link, or one that doesn't work -->
      <template v-else>
        <header class="join-hero">
          <h1 class="join-hero__title">
            {{ problems.length ? "This Channel Link Doesn't Work" : 'Join a Channel With Vela' }}
          </h1>
          <p v-if="!problems.length" class="join-hero__where">
            Channel links open an IRC channel in Vela, on Mac, iPhone and iPad.
          </p>
        </header>

        <div v-if="problems.length" class="join-note join-problem">
          <span class="join-note__icon" aria-hidden="true">!</span>
          <div>
            <p class="join-problem__lead">
              <strong>The link that brought you here is missing something or has a mistake in it:</strong>
            </p>
            <ul class="join-problem__list">
              <li v-for="problem in problems" :key="problem">{{ PROBLEMS[problem] }}</li>
            </ul>
            <p class="join-problem__next">Ask whoever shared it for the link again, and copy all of it this time.</p>
          </div>
        </div>

        <div class="join-actions">
          <a class="join-button join-button--brand" :href="withBase('/guide/install')">Get Vela</a>
          <a class="join-button join-button--alt" :href="withBase('/guide/joining-channels')">Joining Channels</a>
        </div>

        <div class="join-about">
          <slot />
        </div>
      </template>
    </div>
  </div>
</template>

<style scoped>
.join-page {
  max-width: 600px;
  margin: 0 auto;
  padding: 8px 0 24px;
  text-align: center;
}

.join-page__icon {
  display: block;
  width: 88px;
  height: 88px;
  margin: 0 auto 12px;
}

/* A link in the address, before the page has read it: keep the built
 * page's text (no link) out of sight, rather than flash it. If the script
 * never runs, it shows after three seconds anyway. */
html.join-link-pending .join-page:not(.is-ready) .join-page__content {
  visibility: hidden;
  animation: join-reveal 0s linear 3s forwards;
}

@keyframes join-reveal {
  to {
    visibility: visible;
  }
}

.join-hero__eyebrow {
  margin: 0;
  color: var(--vp-c-brand-1);
  font-size: 13px;
  font-weight: 600;
  letter-spacing: 0.06em;
  text-transform: uppercase;
}

.vp-doc .join-hero__title {
  margin: 4px 0 8px;
  padding: 0;
  border: 0;
  font-size: 32px;
  line-height: 1.25;
  overflow-wrap: anywhere;
}

.join-hero__channel {
  color: var(--vp-c-brand-1);
}

.vp-doc .join-hero__where {
  margin: 0 auto;
  max-width: 540px;
  color: var(--vp-c-text-2);
  overflow-wrap: anywhere;
}

.vp-doc .join-hero__website {
  white-space: nowrap;
}

.join-note {
  display: flex;
  gap: 10px;
  align-items: flex-start;
  margin: 16px auto 0;
  padding: 12px 16px;
  max-width: 480px;
  border: 1px solid color-mix(in srgb, var(--vp-c-warning-3) 55%, transparent);
  border-radius: 12px;
  background: var(--vp-c-warning-soft);
  color: var(--vp-c-text-1);
  font-size: 14px;
  line-height: 1.5;
  text-align: left;
}

.join-note__icon {
  flex: none;
  display: inline-grid;
  place-items: center;
  width: 20px;
  height: 20px;
  margin-top: 1px;
  border-radius: 50%;
  background: var(--vp-c-warning-1);
  color: var(--vp-c-bg);
  font-size: 13px;
  font-weight: 800;
  line-height: 1;
}

.join-actions {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 12px;
  margin-top: 24px;
}

.vp-doc a.join-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-height: 44px;
  padding: 0 22px;
  border-radius: 22px;
  font-weight: 600;
  text-decoration: none;
  transition: background-color 0.2s;
}

.vp-doc a.join-button--brand {
  background: var(--vp-button-brand-bg);
  color: var(--vp-button-brand-text);
}

.vp-doc a.join-button--brand:hover {
  background: var(--vp-button-brand-hover-bg);
  color: var(--vp-button-brand-hover-text);
}

.vp-doc a.join-button--alt {
  background: var(--vp-button-alt-bg);
  color: var(--vp-button-alt-text);
}

.vp-doc a.join-button--alt:hover {
  background: var(--vp-button-alt-hover-bg);
  color: var(--vp-button-alt-hover-text);
}

.vp-doc a.join-button:focus-visible,
.join-copy:focus-visible {
  outline: 2px solid var(--vp-c-brand-1);
  outline-offset: 2px;
}

.vp-doc .join-hint {
  margin: 12px 0 0;
  color: var(--vp-c-text-3);
  font-size: 14px;
  line-height: 1.6;
}

.join-other {
  margin-top: 40px;
  text-align: left;
}

.vp-doc .join-other__title {
  margin: 0 0 4px;
  padding: 0;
  border: 0;
  font-size: 20px;
}

.vp-doc .join-other__intro {
  margin: 0 0 12px;
  color: var(--vp-c-text-2);
  line-height: 1.6;
}

.join-details {
  margin: 0;
  border: 1px solid var(--vp-c-border);
  border-radius: 12px;
  background: var(--vp-c-bg-soft);
}

.join-detail {
  display: grid;
  grid-template-columns: 5.5em minmax(0, 1fr) auto;
  gap: 12px;
  align-items: center;
  padding: 10px 12px 10px 16px;
}

.join-detail + .join-detail {
  border-top: 1px solid var(--vp-c-divider);
}

.join-detail dt {
  color: var(--vp-c-text-2);
  font-size: 14px;
  font-weight: 600;
}

.join-detail dd {
  margin: 0;
  min-width: 0;
}

.vp-doc .join-detail__value {
  font-family: var(--vp-font-family-mono);
  font-size: 14px;
  overflow-wrap: anywhere;
}

.vp-doc code.join-detail__value {
  padding: 0;
  background: none;
  color: var(--vela-heading);
}

.join-detail__tls {
  display: inline-block;
  margin-left: 8px;
  padding: 1px 8px;
  border: 1px solid var(--vp-c-border);
  border-radius: 10px;
  color: var(--vp-c-text-2);
  font-size: 12px;
  font-weight: 600;
  vertical-align: 1px;
}

.join-copy {
  min-width: 72px;
  min-height: 32px;
  padding: 0 12px;
  border-radius: 16px;
  background: var(--vp-button-alt-bg);
  color: var(--vp-button-alt-text);
  font-size: 13px;
  font-weight: 600;
  transition: background-color 0.2s;
}

.join-copy:hover {
  background: var(--vp-button-alt-hover-bg);
  color: var(--vp-button-alt-hover-text);
}

.vp-doc .join-other__note {
  margin: 12px 0 0;
  color: var(--vp-c-text-2);
  font-size: 14px;
  line-height: 1.6;
}

.vp-doc .join-privacy {
  margin: 32px 0 0;
  color: var(--vp-c-text-3);
  font-size: 13px;
  line-height: 1.6;
}

.vp-doc .join-problem__lead {
  margin: 0;
  line-height: 1.5;
}

.vp-doc .join-problem__list {
  margin: 8px 0 0;
  padding-left: 1.1em;
}

.vp-doc .join-problem__list li + li {
  margin-top: 4px;
}

.vp-doc .join-problem__next {
  margin: 8px 0 0;
  line-height: 1.5;
}

.join-about {
  margin-top: 40px;
  text-align: left;
}

@media (max-width: 480px) {
  .vp-doc .join-hero__title {
    font-size: 26px;
  }

  .join-actions {
    flex-direction: column;
    align-items: stretch;
  }

  .join-detail {
    grid-template-columns: minmax(0, 1fr) auto;
    gap: 2px 12px;
    padding: 10px 12px;
  }

  .join-detail dt {
    grid-column: 1 / -1;
    font-size: 13px;
  }
}

@media (prefers-reduced-motion: reduce) {
  .vp-doc a.join-button,
  .join-copy {
    transition: none;
  }
}
</style>
