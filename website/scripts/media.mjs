// What the site needs to know about its pictures and clips, read from the
// files themselves with no tools: a WebP's, AVIF's or PNG's pixel size (so
// pages reserve their space), and an MP4's size, codec, whether it has a sound
// track and whether it can start playing before it has all downloaded.
// scripts/generate.mjs measures public/screenshots and public/videos with
// these; scripts/check-site.mjs checks the clips.

/** Pixel size of a WebP, AVIF or PNG file, from its header. */
export function imageSize(bytes) {
  if (bytes.length >= 30 && bytes.toString('ascii', 0, 4) === 'RIFF' && bytes.toString('ascii', 8, 12) === 'WEBP') {
    const chunk = bytes.toString('ascii', 12, 16)
    if (chunk === 'VP8 ') return { width: bytes.readUInt16LE(26) & 0x3fff, height: bytes.readUInt16LE(28) & 0x3fff }
    if (chunk === 'VP8L') {
      const bits = bytes.readUInt32LE(21)
      return { width: (bits & 0x3fff) + 1, height: ((bits >> 14) & 0x3fff) + 1 }
    }
    if (chunk === 'VP8X') return { width: bytes.readUIntLE(24, 3) + 1, height: bytes.readUIntLE(27, 3) + 1 }
  }
  if (bytes.length >= 24 && bytes.readUInt32BE(0) === 0x89504e47) return { width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20) }
  // AVIF: an ftyp box with the avif brand, then the image's size in its
  // ispe (image spatial extents) property, in the meta box near the start.
  if (bytes.length >= 12 && bytes.toString('latin1', 4, 8) === 'ftyp' && bytes.toString('latin1', 8, 12) === 'avif') {
    const at = bytes.indexOf('ispe', 12, 'latin1')
    if (at > 0 && at + 16 <= bytes.length) return { width: bytes.readUInt32BE(at + 8), height: bytes.readUInt32BE(at + 12) }
  }
  return undefined
}

const CONTAINERS = new Set(['moov', 'trak', 'mdia', 'minf', 'stbl'])

/** The boxes (atoms) of an MP4 between `start` and `end`: { type, start, end, body }. */
function boxes(bytes, start, end) {
  const found = []
  let at = start
  while (at + 8 <= end) {
    let size = bytes.readUInt32BE(at)
    const type = bytes.toString('latin1', at + 4, at + 8)
    let body = at + 8
    if (size === 1) {
      if (at + 16 > end) break
      size = Number(bytes.readBigUInt64BE(at + 8))
      body = at + 16
    } else if (size === 0) {
      size = end - at
    }
    if (size < body - at || at + size > end) break
    found.push({ type, start: at, end: at + size, body })
    at += size
  }
  return found
}

/**
 * An MP4's tracks, read from its boxes: for each, its kind (`vide`, `soun`…),
 * codec (`avc1` is H.264) and size. `faststart` is true when the index
 * (moov) comes before the media (mdat), so a browser can start playing it
 * before it has all of it. Undefined for a file that isn't an MP4.
 */
export function mp4Info(bytes) {
  const top = boxes(bytes, 0, bytes.length)
  if (!top.some((box) => box.type === 'ftyp') || !top.some((box) => box.type === 'moov')) return undefined
  const moovIndex = top.findIndex((box) => box.type === 'moov')
  const mdatIndex = top.findIndex((box) => box.type === 'mdat')
  const tracks = []

  const walk = (box, track) => {
    if (box.type === 'trak') {
      const fresh = { kind: undefined, codec: undefined, width: 0, height: 0 }
      for (const child of boxes(bytes, box.body, box.end)) walk(child, fresh)
      tracks.push(fresh)
      return
    }
    if (CONTAINERS.has(box.type)) {
      for (const child of boxes(bytes, box.body, box.end)) walk(child, track)
      return
    }
    if (!track) return
    if (box.type === 'tkhd') {
      // Width and height (16.16 fixed point) close the box, after the matrix.
      const version = bytes[box.body]
      const at = box.body + (version === 1 ? 88 : 76)
      if (at + 8 <= box.end) {
        track.width = bytes.readUInt32BE(at) >>> 16
        track.height = bytes.readUInt32BE(at + 4) >>> 16
      }
    } else if (box.type === 'hdlr' && box.body + 12 <= box.end) {
      track.kind = bytes.toString('latin1', box.body + 8, box.body + 12)
    } else if (box.type === 'stsd' && box.body + 16 <= box.end) {
      // version and flags, the entry count, then the first sample entry's box.
      track.codec = bytes.toString('latin1', box.body + 12, box.body + 16)
    }
  }
  walk(top[moovIndex], undefined)

  const video = tracks.find((track) => track.kind === 'vide')
  return {
    tracks,
    width: video?.width ?? 0,
    height: video?.height ?? 0,
    codec: video?.codec,
    hasAudio: tracks.some((track) => track.kind === 'soun'),
    faststart: mdatIndex === -1 || moovIndex < mdatIndex,
  }
}

/** What's wrong with a clip for the site, in words: no H.264 video, a sound track, or its index at the end. */
export function clipProblems(info) {
  if (!info) return ["isn't an MP4"]
  const problems = []
  if (!info.codec) problems.push('has no video track')
  else if (info.codec !== 'avc1' && info.codec !== 'avc3') problems.push(`is ${info.codec}, not H.264 (avc1), which every browser plays`)
  if (info.hasAudio) problems.push('has a sound track; clips are silent (ffmpeg -an)')
  if (!info.faststart) problems.push("keeps its index at the end, so it can't start playing until it has all downloaded (ffmpeg -movflags +faststart)")
  return problems
}
