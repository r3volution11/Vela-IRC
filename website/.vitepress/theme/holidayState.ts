// What this visit shows for the holidays (holidays.ts), worked out once on
// the client from the visitor's date and the first page's address, so a
// preview link's `?holiday=snow` lasts as the visitor moves around the site.
// Client only: call it from onMounted.
import { hatFlop, holidayFor, snowFlow, type HatFlop, type Holiday } from './holidays'

export type HolidayVisit = {
  holiday: Holiday | null
  hat: HatFlop
  flow: boolean
}

let visit: HolidayVisit | undefined

export function holidayVisit(): HolidayVisit {
  if (!visit) {
    const search = location.search
    visit = { holiday: holidayFor(new Date(), search), hat: hatFlop(search), flow: snowFlow(search) }
  }
  return visit
}
