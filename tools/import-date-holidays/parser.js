const weekdays = 'monday tuesday wednesday thursday friday saturday sunday'.split(' ')
const months = 'january february march april may june july august september october november december'.split(' ')

function anchor(month, day) {
  month = Number(month)
  day = Number(day)
  if (day > 0 && day <= [0, 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month]) {
    return { month, day }
  }
}

function expression(text) {
  let m = /^(\d\d)-(\d\d)$/.exec(text)
  if (m && anchor(m[1], m[2])) return { kind: 'fixed', ...anchor(m[1], m[2]) }
  if (/^\d{4}-\d\d-\d\d$/.test(text) && Number.isFinite(Date.parse(text)) &&
      new Date(text).toISOString().startsWith(text)) return { kind: 'oneOff', date: text }

  m = /^(easter|orthodox)(?: ([+-]?\d+))?$/.exec(text)
  if (m && Math.abs(Number(m[2] ?? 0)) <= 400) {
    return { kind: m[1] === 'easter' ? 'easter' : 'orthodoxEaster', offset: Number(m[2] ?? 0) }
  }
  m = /^(last|[1-5](?:st|nd|rd|th)) (\w+) in (\w+)$/.exec(text)
  if (m && weekdays.includes(m[2]) && months.includes(m[3])) {
    return { kind: 'nthWeekdayInMonth', weekday: m[2], nth: m[1] === 'last' ? -1 : Number(m[1][0]),
      month: months.indexOf(m[3]) + 1 }
  }
  m = /^(?:([1-5])(?:st|nd|rd|th) )?(\w+) (before|after) (\d\d)-(\d\d)$/.exec(text)
  if (m && weekdays.includes(m[2])) {
    const nth = Number(m[1] ?? 1)
    const base = anchor(m[4], m[5])
    if (!base) return
    const index = (Date.UTC(2000, base.month - 1, base.day) - Date.UTC(2000, 0, 1)) / 86400000
    if ((m[3] === 'before' ? index : 365 - index) < 7 * nth) return
    return { kind: 'weekdayRelative', weekday: m[2], direction: m[3], nth, ...base }
  }
}

function fallback(text) {
  if (/\bp\d+d/.test(text)) return 'multi-day duration'
  if (/^julian /.test(text)) return 'Julian calendar'
  if (/\b(nisan|tishrei)\b/.test(text)) return 'Hebrew calendar'
  if (/^\d+ (muharram|ramadan|shawwal|dhu al-hijjah|rabi al-awwal|shaban|rajab)\b/.test(text)) return 'Islamic calendar'
  if (/in even years|every \d+ years/.test(text)) return 'year cycle'
  if (/ before | after /.test(text)) return 'unsupported relative date or year crossing'
  return 'unsupported expression'
}

// date-holidays ends intervals at the start of the upper bound. V1 includes the last year.
function intervals(text, active) {
  const lower = text.match(/ since (\d{4})\b/)?.[1]
  const upper = text.match(/ prior to (\d{4})\b/)?.[1]
  if (!lower && !upper && !active) return {}
  const ranges = []
  for (const { from, to } of active ?? [{}]) {
    if ([from, to].some(v => v != null && !/^\d{4}(-01-01)?$/.test(v))) return { reason: 'partial-year bound' }
    const start = Math.max(Number(lower ?? 0), parseInt(from ?? 0, 10))
    const end = Math.min(Number(upper ?? Infinity), to == null ? Infinity : parseInt(to, 10)) - 1
    if (start <= end) ranges.push({ ...(start && { from: start }), ...(end !== Infinity && { to: end }) })
  }
  return ranges.length ? { active: ranges } : { reason: 'empty active interval' }
}

export function parseRule(key, options = {}) {
  if (options.disable || options.enable) return { reason: 'disable/enable exceptions' }
  let text = key.toLowerCase().trim()
  const bounds = intervals(text, options.active)
  if (bounds.reason) return bounds
  text = text.replace(/(?: (?:and )?(?:since|prior to) \d{4})+$/, '')
    .replace(/ \d{1,2}:\d\d(?: if \w+ then \d{1,2}:\d\d)?(?= |$)/, '')
  const only = text.startsWith('substitutes ')
  const [base, ...conditions] = text.replace(/^substitutes /, '').split(' if ')
  const both = base.endsWith(' and')
  const date = expression(base.replace(/ and$/, ''))
  if (!date || ((only || both) && !conditions.length)) return { reason: fallback(text) }

  const rule = { date, type: options.type ?? 'public', ...bounds }
  if (!conditions.length) return { rules: [rule] }

  const cases = []
  const seen = new Set()
  for (const condition of conditions) {
    const m = /^([a-z, ]+) then (next|previous) (\w+)$/.exec(condition)
    if (!m || !weekdays.includes(m[3])) return { reason: 'unsupported shift' }
    const on = m[1].split(/,\s*/)
    for (const day of on) {
      if (!weekdays.includes(day) || seen.has(day)) return { reason: 'invalid or overlapping shift cases' }
      seen.add(day)
    }
    cases.push({ on, direction: m[2], weekday: m[3] })
  }
  const shifted = { ...rule, shift: { substituteOnly: only || both, cases } }
  return { rules: both ? [rule, shifted] : [shifted] }
}
