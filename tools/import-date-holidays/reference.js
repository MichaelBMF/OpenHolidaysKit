import { readFileSync } from 'node:fs'
import Holidays from 'date-holidays'

// Keep upstream's host-local active bounds independent of the machine running the import.
process.env.TZ = 'UTC'
export const read = path => JSON.parse(readFileSync(path, 'utf8'))
export const countries = read('countries.json')
export const pkg = 'node_modules/date-holidays'
export const raw = read(pkg + '/data/holidays.json')
export const version = read(pkg + '/package.json').version
export const source = { name: 'date-holidays', url: 'https://github.com/commenthol/date-holidays',
  license: 'CC-BY-SA-4.0', revision: version }
if (raw.license !== source.license || read('package.json').dependencies['date-holidays'] !== version) {
  throw Error('Review the upstream license and exact version before importing')
}

export function* profiles(code, node = raw.holidays[code]) {
  if (!/^[A-Z]{2}(-[A-Z0-9]{1,6})*$/.test(code)) throw Error('Invalid profile code ' + code)
  const ref = node._days && [node._days].flat().reduce((obj, part) => obj[part], raw.holidays)
  if (ref && !ref.days) throw Error('Missing _days target for ' + code)
  yield { code, node, days: { ...ref?.days, ...node.days } }
  for (const [part, child] of Object.entries({ ...node.states, ...node.regions })) {
    yield* profiles(code + '-' + part, child)
  }
}

export function calendar(profile) {
  const hd = new Holidays(...profile.split('-'))
  hd.setLanguages('en')
  return hd
}

// The Hijri table runs out silently. An unbounded lunar holiday must occur at least once
// in each Gregorian year. Probe separately so overrides and duplicate filtering cannot hide it.
export function supportedYears(code) {
  const lunar = [...profiles(code)].some(({ days }) => Object.keys(days).some(key =>
    /^\d+ (Muharram|Ramadan|Shawwal|Dhu al-Hijjah|Rabi al-awwal|Shaban|Rajab)\b/.test(key)))
  const years = { from: 2000, to: 2099 }
  if (lunar) {
    const probe = new Holidays()
    if (!probe.setHoliday('1 Shawwal', 'probe')) throw Error('Cannot probe Hijri calendar')
    const available = y => probe.getHolidays(y).length > 0
    if (!available(2026)) throw Error('No Hijri dates for 2026')
    years.from = years.to = 2026
    while (years.from > 2000 && available(years.from - 1)) years.from--
    while (years.to < 2099 && available(years.to + 1)) years.to++
  }
  return years
}

export function* occurrences(hd, years) {
  for (let year = years.from; year <= years.to; year++) {
    for (const h of hd.getHolidays(year)) {
      const first = h.date.slice(0, 10)
      const days = Number(h.rule.match(/\bP(\d+)D/)?.[1] ?? 1)
      for (let i = 0; i < days; i++) {
        const date = i ? new Date(Date.parse(first) + i * 86400000).toISOString().slice(0, 10) : first
        if (Number(date.slice(0, 4)) <= years.to) {
          yield { date, type: h.type, name: h.name, rule: h.rule, substitute: !!h.substitute }
        }
      }
    }
  }
}
