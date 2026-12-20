// What this visit shows for the holidays (holidays.ts), worked out once on
// the client from the visitor's date and the first page's address, so a
// preview link's `?holiday=snow` lasts as the visitor moves around the site.
// Client only: call it from onMounted.
import { holidayFor, type Holiday } from './holidays'

export type HolidayVisit = {
  holiday: Holiday | null
}

let visit: HolidayVisit | undefined

export function holidayVisit(): HolidayVisit {
  visit ??= { holiday: holidayFor(new Date(), location.search) }
  return visit
}
