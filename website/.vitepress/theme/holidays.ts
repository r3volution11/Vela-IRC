// Seasonal touches on velairc.app, by the visitor's own calendar: snow on the
// home page's hero through December (HolidaySnow.vue). Each season is a span
// of days in the visitor's local date, so it turns itself off on time with no
// deploy. A later holiday is another row in SEASONS.
//
// `?holiday=snow` shows a season on any date, for previews and checks, and
// `?holiday=off` hides whatever the date would show.

export type Holiday = 'snow'

/** A month (1–12) and a day of that month. */
export type MonthDay = readonly [month: number, day: number]

export type Season = {
  holiday: Holiday
  /** The first day, inclusive. */
  from: MonthDay
  /** The last day, inclusive. Earlier in the year than `from` means the season wraps past New Year. */
  to: MonthDay
}

export const SEASONS: readonly Season[] = [
  { holiday: 'snow', from: [12, 1], to: [12, 31] },
]

const dayKey = ([month, day]: MonthDay) => month * 100 + day

/** Whether a local date falls in a season, both ends included. */
export function inSeason(date: Date, season: Season): boolean {
  const today = dayKey([date.getMonth() + 1, date.getDate()])
  const from = dayKey(season.from)
  const to = dayKey(season.to)
  return from <= to ? today >= from && today <= to : today >= from || today <= to
}

/** The holiday a local date shows, if any: the first season it falls in. */
export function seasonalHoliday(date: Date, seasons: readonly Season[] = SEASONS): Holiday | null {
  return seasons.find((season) => inSeason(date, season))?.holiday ?? null
}

const isHoliday = (value: string | null): value is Holiday => SEASONS.some((season) => season.holiday === value)

/**
 * The holiday to show: `?holiday=<name>` on any date, none with
 * `?holiday=off`, and otherwise what the visitor's local date shows. An
 * unknown name falls back to the date.
 */
export function holidayFor(date: Date, search = ''): Holiday | null {
  const asked = new URLSearchParams(search).get('holiday')
  if (asked === 'off') return null
  if (isHoliday(asked)) return asked
  return seasonalHoliday(date)
}

// ─── While the maintainer chooses (removed once a look is picked) ────────

/** The three looks on offer: a light flurry, snowfall with depth, and depth with a Santa hat in the nav. */
export type SnowLook = 'a' | 'b' | 'c'

/** `?look=a|b|c`; B without one. */
export function snowLook(search = ''): SnowLook {
  const look = new URLSearchParams(search).get('look')?.toLowerCase()
  return look === 'a' || look === 'b' || look === 'c' ? look : 'b'
}

/** With Reduce Motion: `?reduced=off` shows no snow, and otherwise a still frame. */
export type ReducedSnow = 'still' | 'off'

export function reducedSnow(search = ''): ReducedSnow {
  return new URLSearchParams(search).get('reduced') === 'off' ? 'off' : 'still'
}

/** `?flow=on`: flakes flow around the pictures under the hero and rest on their tops (a possible extra, off by default). */
export function snowFlow(search = ''): boolean {
  return new URLSearchParams(search).get('flow') === 'on'
}
