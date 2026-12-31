<script setup lang="ts">
// The home page's hero (in place of VitePress's own, in the home-hero-before
// slot): Vela's welcome scene by night in dark mode and by day in light
// mode, with the lockup, the line, the ways to get Vela for the visitor's
// device, and Vela on a Mac with an iPhone in front of it. It's the frame
// the home page's intro lands on (the media remake's hero B), built from
// the same pieces: the scene's own layers (public/hero/<night|day>/, from
// the app's welcome-scene code), the sky as the intro draws it, and real
// captures of the app.
//
// As the page scrolls, the scene keeps on with the intro's crane down
// through the land: the sky, with Vela's stars and the moon, falls behind
// and moves up slowly, and the land rises past it, the near banks and the
// stargazer's hill most and the far ridge least, so the mountains close up
// and flatten toward the horizon. Then the scene fades into the page.
// Only transforms move, by CSS scroll-driven animations where the browser
// has them (vela.css, Home Hero) and a passive scroll listener where it
// doesn't. With Reduce Motion, nothing moves.
//
// Everything is in the page for everyone; CSS shows the theme's pictures
// and the visitor's ways to get Vela (data-vela-for), so nothing changes
// after the page loads.
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { withBase } from 'vitepress'
import HomeRequirements from './HomeRequirements.vue'
import HolidaySnow from './HolidaySnow.vue'

const hero = ref<HTMLElement>()

// How strong the move is (vela.css): soft, the default (Doug C. Hardester's
// pick: felt more than seen), deep or off. ?parallax= picks one, and
// ?shade=stay keeps the night shade behind the text rather than on the
// ridge, for comparing them while the look is decided.
const parallax = ref('soft')
const shade = ref('drift')

const mac = {
  alt: 'Vela on a Mac: #ergo on the Ergo IRCv3 testnet, with last night’s messages under Yesterday and this morning’s under Today, reactions, a reply and formatted text, beside the sidebar of networks and channels',
  widths: [860, 1290, 1720, 2560],
  // 860 of the hero's 1440 at full width, and most of the column below that.
  sizes: '(min-width: 1280px) 59.7vw, (min-width: 640px) 86vw, 92vw',
}
const iphone = {
  alt: 'Vela on an iPhone: #vela, with a GIF of the Moon, reactions, replies and a link card',
  widths: [240, 480, 720],
  sizes: '(min-width: 1280px) 14.9vw, (min-width: 640px) 25vw, 36vw',
}
const srcset = (theme: 'night' | 'day', name: 'mac' | 'iphone', widths: number[]) =>
  widths.map((w) => `${withBase(`/hero/${theme}/${name}-${w}.webp`)} ${w}w`).join(', ')

let frame = 0
let stop: (() => void) | undefined

onMounted(() => {
  const el = hero.value
  if (!el) return
  const query = new URLSearchParams(location.search)
  const asked = query.get('parallax')
  if (asked === 'soft' || asked === 'off' || asked === 'deep') parallax.value = asked
  const shadeAsked = query.get('shade')
  if (shadeAsked === 'drift' || shadeAsked === 'stay') shade.value = shadeAsked
  // Browsers without scroll-driven animations get the same move from a
  // passive scroll listener: the scroll, once a frame at most, and only
  // while it changes, which it stops doing a screen down.
  if (CSS.supports('animation-timeline: scroll()')) return
  const motion = matchMedia('(prefers-reduced-motion: reduce)')
  if (motion.matches) return
  el.classList.add('vela-hero--scripted')
  // On the stage, which holds the layers, and the text, which holds the
  // night shade, so a frame restyles only those.
  const targets = [el.querySelector<HTMLElement>('.vela-hero__stage'), el.querySelector<HTMLElement>('.vela-hero__text')]
    .filter((target): target is HTMLElement => !!target)
  let last = -1
  const apply = () => {
    frame = 0
    const y = Math.min(Math.max(window.scrollY, 0), window.innerHeight)
    if (y === last) return
    last = y
    for (const target of targets) target.style.setProperty('--vela-hero-scroll', `${y}px`)
  }
  const onScroll = () => { if (!frame) frame = requestAnimationFrame(apply) }
  window.addEventListener('scroll', onScroll, { passive: true })
  apply()
  stop = () => {
    window.removeEventListener('scroll', onScroll)
    if (frame) cancelAnimationFrame(frame)
  }
})

onBeforeUnmount(() => stop?.())
</script>

<template>
  <section ref="hero" class="vela-hero" :data-parallax="parallax" :data-shade="shade" aria-labelledby="vela-hero-title">
    <!-- The welcome scene, back to front. Decorative: its pictures are CSS
         backgrounds, so only the theme's load. -->
    <div class="vela-hero__scene" aria-hidden="true">
      <div class="vela-hero__stage">
        <div class="vela-hero__layer vela-hero__sky">
          <div class="vela-hero__fill vela-hero__sky-ground" />
          <div class="vela-hero__fill vela-hero__stars" />
          <div class="vela-hero__moon" />
        </div>
        <div class="vela-hero__layer vela-hero__far">
          <div class="vela-hero__land vela-hero__land--far" />
          <div class="vela-hero__fill vela-hero__mid" />
          <div class="vela-hero__land vela-hero__light vela-hero__light--far" />
          <div class="vela-hero__land vela-hero__scan vela-hero__scan--far" />
        </div>
        <div class="vela-hero__layer vela-hero__masses">
          <div class="vela-hero__land vela-hero__land--masses" />
          <div class="vela-hero__land vela-hero__light vela-hero__light--masses" />
          <div class="vela-hero__land vela-hero__scan vela-hero__scan--masses" />
        </div>
        <div class="vela-hero__layer vela-hero__valley">
          <div class="vela-hero__land vela-hero__land--valley" />
          <div class="vela-hero__land vela-hero__land--spurs" />
          <div class="vela-hero__land vela-hero__light vela-hero__light--valley" />
          <div class="vela-hero__land vela-hero__scan vela-hero__scan--valley" />
        </div>
        <div class="vela-hero__layer vela-hero__near">
          <div class="vela-hero__land vela-hero__land--banks" />
          <div class="vela-hero__land vela-hero__land--figure" />
          <div class="vela-hero__land vela-hero__land--front" />
          <div class="vela-hero__land vela-hero__light vela-hero__light--near" />
          <div class="vela-hero__land vela-hero__scan vela-hero__scan--near" />
        </div>
        <div class="vela-hero__vignette" />
      </div>
      <div class="vela-hero__bleed" />
    </div>

    <!-- December's snow (holidays.ts), over the scene and behind the rest. -->
    <HolidaySnow />

    <div class="vela-hero__text">
      <h1 id="vela-hero-title" class="vela-hero__lockup">
        <img class="vela-hero__mark dark-only" :src="withBase('/hero/night/mark.svg')" alt="" width="211" height="212" />
        <img class="vela-hero__mark light-only" :src="withBase('/hero/day/mark.svg')" alt="" width="211" height="212" />
        <span class="vela-hero__word">Vela</span>
      </h1>
      <p class="vela-hero__tagline">
        A modern IRC client for Mac, iPhone and iPad.
        <br />Make it look and work the way you want.
      </p>
      <HomeRequirements />
    </div>

    <!-- The app: real captures, the Mac's window behind and the iPhone in
         front of its lower left corner. The dark window loads first, as the
         page's largest picture; the light ones are lazy, so only the mode's
         load. -->
    <div class="vela-hero__devices">
      <div class="vela-hero__mac">
        <img
          class="dark-only"
          :srcset="srcset('night', 'mac', mac.widths)"
          :sizes="mac.sizes"
          :src="withBase('/hero/night/mac-1720.webp')"
          :alt="mac.alt"
          width="2560"
          height="1504"
          fetchpriority="high"
        />
        <img
          class="light-only"
          :srcset="srcset('day', 'mac', mac.widths)"
          :sizes="mac.sizes"
          :src="withBase('/hero/day/mac-1720.webp')"
          :alt="mac.alt"
          width="2560"
          height="1504"
          loading="lazy"
        />
      </div>
      <div class="vela-hero__iphone">
        <img
          class="dark-only"
          :srcset="srcset('night', 'iphone', iphone.widths)"
          :sizes="iphone.sizes"
          :src="withBase('/hero/night/iphone-480.webp')"
          :alt="iphone.alt"
          width="1320"
          height="2868"
          loading="lazy"
          decoding="async"
        />
        <img
          class="light-only"
          :srcset="srcset('day', 'iphone', iphone.widths)"
          :sizes="iphone.sizes"
          :src="withBase('/hero/day/iphone-480.webp')"
          :alt="iphone.alt"
          width="1320"
          height="2868"
          loading="lazy"
          decoding="async"
        />
      </div>
    </div>
  </section>
</template>
