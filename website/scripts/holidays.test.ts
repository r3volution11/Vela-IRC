// Checks when the site's holiday touches show (theme/holidays.ts): December's
// snow, by the visitor's own local date, and the preview overrides.
//   npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  SEASONS,
  holidayFor,
  inSeason,
  reducedSnow,
  seasonalHoliday,
  snowFlow,
  snowLook,
  type Season,
} from '../.vitepress/theme/holidays.ts'

// Local dates, as a visitor's browser sees them.
const day = (year: number, month: number, date: number, hour = 12) => new Date(year, month - 1, date, hour)

test('snow falls from December 1 to December 31, both included', () => {
  assert.equal(seasonalHoliday(day(2026, 12, 1, 0)), 'snow')
  assert.equal(seasonalHoliday(day(2026, 12, 18)), 'snow')
  assert.equal(seasonalHoliday(day(2026, 12, 25)), 'snow')
  assert.equal(seasonalHoliday(day(2026, 12, 31, 23)), 'snow')
})

test('no snow the rest of the year, from New Year on', () => {
  assert.equal(seasonalHoliday(day(2026, 11, 30, 23)), null)
  assert.equal(seasonalHoliday(day(2027, 1, 1, 0)), null)
  assert.equal(seasonalHoliday(day(2027, 6, 15)), null)
  for (let month = 1; month <= 11; month++) {
    assert.equal(seasonalHoliday(day(2027, month, 1)), null, `month ${month}`)
    assert.equal(seasonalHoliday(day(2027, month, 28)), null, `month ${month}`)
  }
})

test('the visitor\'s local date decides, not UTC', () => {
  // 11:30 pm on New Year's Eve in the visitor's time zone is still December,
  // whatever the UTC date; just after midnight is January.
  assert.equal(seasonalHoliday(new Date(2026, 11, 31, 23, 30)), 'snow')
  assert.equal(seasonalHoliday(new Date(2027, 0, 1, 0, 1)), null)
})

test('a season can wrap past New Year', () => {
  const winter: Season = { holiday: 'snow', from: [12, 20], to: [1, 6] }
  assert.equal(inSeason(day(2026, 12, 19), winter), false)
  assert.equal(inSeason(day(2026, 12, 20), winter), true)
  assert.equal(inSeason(day(2027, 1, 1), winter), true)
  assert.equal(inSeason(day(2027, 1, 6), winter), true)
  assert.equal(inSeason(day(2027, 1, 7), winter), false)
  assert.equal(seasonalHoliday(day(2027, 1, 3), [winter]), 'snow')
})

test('every season names real days', () => {
  for (const { from, to } of SEASONS) {
    for (const [month, date] of [from, to]) {
      assert.ok(month >= 1 && month <= 12, `month ${month}`)
      assert.ok(date >= 1 && date <= new Date(2024, month, 0).getDate(), `day ${month}/${date}`)
    }
  }
})

test('?holiday=snow shows snow on any date, and ?holiday=off hides it', () => {
  assert.equal(holidayFor(day(2027, 7, 4), '?holiday=snow'), 'snow')
  assert.equal(holidayFor(day(2026, 12, 24), '?holiday=off'), null)
  assert.equal(holidayFor(day(2026, 12, 24), '?device=mac&holiday=off'), null)
  assert.equal(holidayFor(day(2026, 12, 24), ''), 'snow')
  assert.equal(holidayFor(day(2027, 7, 4), ''), null)
  // An unknown holiday falls back to the date.
  assert.equal(holidayFor(day(2027, 7, 4), '?holiday=fireworks'), null)
  assert.equal(holidayFor(day(2026, 12, 24), '?holiday=fireworks'), 'snow')
})

test('the preview looks: A, B or C, and B without one', () => {
  assert.equal(snowLook('?holiday=snow&look=a'), 'a')
  assert.equal(snowLook('?look=C'), 'c')
  assert.equal(snowLook('?look=z'), 'b')
  assert.equal(snowLook(''), 'b')
  assert.equal(reducedSnow('?reduced=off'), 'off')
  assert.equal(reducedSnow('?reduced=still'), 'still')
  assert.equal(reducedSnow(''), 'still')
  assert.equal(snowFlow('?holiday=snow&flow=on'), true)
  assert.equal(snowFlow('?flow=off'), false)
  assert.equal(snowFlow(''), false)
})
