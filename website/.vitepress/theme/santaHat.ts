// A Santa hat for the Vela icon in the nav bar (HolidayHat.vue), drawn in the
// app's illustration style: shaded with gradients and lit from the top left,
// with a soft shadow and no outlines. It sits on the icon's top-left corner.
export const SANTA_HAT = `<svg viewBox="0 0 64 48" width="27" height="20.25" xmlns="http://www.w3.org/2000/svg" focusable="false">
<defs>
  <linearGradient id="vela-hat-red" x1="14" y1="8" x2="50" y2="38" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#f25a5e"/>
    <stop offset="0.45" stop-color="#d42a33"/>
    <stop offset="1" stop-color="#8e0f19"/>
  </linearGradient>
  <linearGradient id="vela-hat-sheen" x1="12" y1="0" x2="34" y2="0" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#ffffff" stop-opacity="0.32"/>
    <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
  </linearGradient>
  <radialGradient id="vela-hat-fold" cx="44" cy="15" r="10" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#4a0309" stop-opacity="0.55"/>
    <stop offset="1" stop-color="#4a0309" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="vela-hat-band-shade" x1="0" y1="26" x2="0" y2="34" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#3d0208" stop-opacity="0"/>
    <stop offset="1" stop-color="#3d0208" stop-opacity="0.5"/>
  </linearGradient>
  <linearGradient id="vela-hat-fur" x1="0" y1="27" x2="0" y2="45" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#ffffff"/>
    <stop offset="0.55" stop-color="#eef2f6"/>
    <stop offset="1" stop-color="#b9c5d2"/>
  </linearGradient>
  <radialGradient id="vela-hat-pom" cx="53" cy="17" r="7.5" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#ffffff"/>
    <stop offset="0.5" stop-color="#f1f4f8"/>
    <stop offset="1" stop-color="#b3bfcc"/>
  </radialGradient>
  <clipPath id="vela-hat-cone-clip">
    <path d="M13 35C15 22 21 10 31 7C40 4.5 49 8 55 18C51 14 45 13 41 16.5C43 23 46 29 50 34Z"/>
  </clipPath>
  <filter id="vela-hat-shadow" x="-20%" y="-20%" width="140%" height="150%">
    <feDropShadow dx="0" dy="0" stdDeviation="0.6" flood-color="#0b1020" flood-opacity="0.35"/>
    <feDropShadow dx="0.6" dy="1.8" stdDeviation="1.4" flood-color="#0b1020" flood-opacity="0.4"/>
  </filter>
</defs>
<g filter="url(#vela-hat-shadow)" transform="rotate(-10 31 38)">
  <path d="M13 35C15 22 21 10 31 7C40 4.5 49 8 55 18C51 14 45 13 41 16.5C43 23 46 29 50 34Z" fill="url(#vela-hat-red)"/>
  <g clip-path="url(#vela-hat-cone-clip)">
    <path d="M13 35C15 22 21 10 31 7L28 35Z" fill="url(#vela-hat-sheen)"/>
    <circle cx="44" cy="15" r="10" fill="url(#vela-hat-fold)"/>
    <rect x="8" y="26" width="48" height="10" fill="url(#vela-hat-band-shade)"/>
  </g>
  <g fill="url(#vela-hat-fur)">
    <rect x="9" y="32" width="45" height="10.5" rx="5.25"/>
    <circle cx="10.6" cy="37.4" r="3.6"/>
    <circle cx="12.6" cy="33.2" r="3.3"/>
    <circle cx="17.8" cy="31.6" r="3.9"/>
    <circle cx="24.2" cy="31.3" r="3.6"/>
    <circle cx="30.2" cy="30.6" r="4.1"/>
    <circle cx="36.6" cy="31.4" r="3.5"/>
    <circle cx="42.4" cy="30.9" r="3.9"/>
    <circle cx="48.3" cy="32" r="3.5"/>
    <circle cx="52.2" cy="35.2" r="3.2"/>
  </g>
  <circle cx="55" cy="19.5" r="6" fill="url(#vela-hat-pom)"/>
</g>
</svg>`
