// What this visit shows for the holidays (holidays.ts), worked out once on
// the client from the visitor's date and the first page's address, so a
// preview link's `?holiday=snow` lasts as the visitor moves around the site.
// Client only: call it from onMounted.
import { holidayFor, reducedSnow, snowFlow, snowLook, type Holiday, type ReducedSnow, type SnowLook } from './holidays'

export type HolidayVisit = {
  holiday: Holiday | null
  look: SnowLook
  reduced: ReducedSnow
  flow: boolean
}

let visit: HolidayVisit | undefined

export function holidayVisit(): HolidayVisit {
  if (!visit) {
    const search = location.search
    visit = { holiday: holidayFor(new Date(), search), look: snowLook(search), reduced: reducedSnow(search), flow: snowFlow(search) }
  }
  return visit
}
