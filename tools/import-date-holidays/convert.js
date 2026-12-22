import { execFileSync } from 'node:child_process'
import { parseRule } from './parser.js'
import { calendar, countries, occurrences, profiles, raw, read, source, supportedYears } from './reference.js'

const overrides = read('overrides.json')
const knownProfiles = new Set(countries.flatMap(cc => [...profiles(cc)].map(p => p.code)))
for (const { profile } of overrides) {
  if (!knownProfiles.has(profile)) throw Error('Unknown override profile ' + profile)
}

// Evaluate each distinct candidate once, including adjacent rule years for shifted dates.
function candidates() {
  const unique = new Map()
  for (const cc of countries) {
    for (const { days } of profiles(cc)) {
      for (const [key, day] of Object.entries(days)) {
        if (!day) continue
        for (const rule of parseRule(key, day).rules ?? []) unique.set(JSON.stringify(rule), rule)
      }
    }
  }
  const dates = JSON.parse(execFileSync('python3', ['-I', 'evaluate.py'], {
    input: JSON.stringify([...unique.values()]), maxBuffer: 16 * 1024 * 1024
  }))
  return new Map([...unique.keys()].map((key, i) => [key, dates[i]]))
}
let evaluated

function translations(name, languages) {
  const values = typeof name === 'string' ? { [languages[0]]: name } : name
  const en = values.en ?? languages.map(lang => values[lang]).find(Boolean) ?? Object.values(values)[0]
  const names = { en }
  for (const lang of ['de', ...languages]) {
    const base = lang.split('-')[0]
    const value = values[lang] ?? values[base]
    if (value && !names[base]) names[base] = value
  }
  return names
}

function substituteNames(hd, sample, names, languages) {
  if (!sample) return names
  const result = { en: sample.name }
  for (const lang of new Set(['de', ...languages])) {
    if (lang === 'en') continue
    hd.setLanguages(lang)
    const match = hd.getHolidays(Number(sample.date.slice(0, 4))).find(h =>
      h.rule === sample.rule && h.date.startsWith(sample.date))
    if (match && (names[lang] || match.name !== sample.name)) result[lang] = match.name
  }
  hd.setLanguages('en')
  return result
}

function identities() {
  const ids = new Map()
  const used = new Set()
  return (key, name) => {
    if (ids.has(key)) return ids.get(key)
    const slug = name.normalize('NFKD').toLowerCase().replace(/\p{Mark}|['’]/gu, '')
      .replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')
    if (!slug) throw Error('Cannot create id for ' + name)
    let id = slug
    for (let i = 2; used.has(id) || used.has(id + '-substitute'); i++) id = slug + '-' + i
    ids.set(key, id)
    used.add(id)
    if (key.includes(' and if ')) used.add(id + '-substitute')
    return id
  }
}

function convert(key, day, id, names, substitute, entries, report, profile) {
  const { rules, reason } = parseRule(key, day)
  const { from, to } = report.years
  const actual = entries.map(h => JSON.stringify([h.date, h.type, h.name])).sort()
  if (rules) {
    const expected = []
    const converted = rules.map((rule, i) => {
      const label = rule.shift?.substituteOnly ? substitute : names
      for (const date of evaluated.get(JSON.stringify(rule))) {
        const year = Number(date.slice(0, 4))
        if (from <= year && year <= to) expected.push(JSON.stringify([date, rule.type, label.en]))
      }
      return { id: i ? id + '-substitute' : id, ...rule, names: label }
    })
    if (JSON.stringify(expected.sort()) === JSON.stringify(actual)) {
      return converted
    }
  }

  // A dateList has one name. Keep distinct substitute labels on their own rule.
  const groups = new Map()
  for (const entry of entries) {
    const label = entry.substitute ? substitute : names
    if (entry.name !== label.en) throw Error(`Unexpected name for ${profile} ${key}: ${entry.name}`)
    const suffix = entry.substitute && key.includes(' and if ') ? '-substitute' : ''
    if (!groups.has(suffix)) groups.set(suffix, {
      id: id + suffix, date: { kind: 'dateList', dates: [] }, type: entry.type, names: label
    })
    groups.get(suffix).date.dates.push(entry.date)
  }
  if (!groups.size) {
    report.notes.push({ profile, rule: key, reason: (reason ?? 'no exact conversion') + ', no occurrences' })
  }
  for (const rule of groups.values()) {
    rule.date.dates.sort()
    report.precomputed.push({ profile, id: rule.id, rule: key,
      reason: reason ?? 'expression differs from upstream output' })
  }
  return [...groups.values()]
}

export function importCountry(cc, dataVersion) {
  evaluated ??= candidates()
  const years = supportedYears(cc)
  const langs = raw.holidays[cc].langs
  const languages = [...new Set(langs.map(l => l.split('-')[0]))]
  const report = { code: cc, years, profiles: 0, rules: { converted: 0, precomputed: 0 },
    precomputed: [], errors: [], notes: [] }
  const idFor = identities()
  const levels = new Map()
  const reference = new Map()
  for (const { code, node, days } of profiles(cc)) {
    report.profiles++
    const parent = levels.get(code.split('-').slice(0, -1).join('-'))
    const level = { code, names: translations(node.names ?? node.name, langs), rules: [] }
    if (parent) (parent.level.subdivisions ??= []).push(level)
    else Object.assign(level, { languages, years })
    const inherited = new Map(parent?.rules)
    const hd = calendar(code)
    const entries = [...occurrences(hd, years)]
    reference.set(code, entries)
    const byKey = new Map()
    for (const h of entries) {
      if (!byKey.has(h.rule)) byKey.set(h.rule, [])
      byKey.get(h.rule).push(h)
    }
    // A profile may change fallback language or suppress duplicate occurrences even
    // without an explicit override. Materialize only keys whose observed result changed.
    const effective = { ...parent?.effective, ...days }
    levels.set(code, { level, rules: inherited, effective, byKey })
    for (const key of Object.keys(parent?.effective ?? {})) {
      if (key in days || !effective[key]) continue
      if (JSON.stringify(parent.byKey.get(key)) !== JSON.stringify(byKey.get(key))) {
        days[key] = effective[key]
      }
    }
    for (const [key, day] of Object.entries(days)) {
      const previous = inherited.get(key) ?? []
      let next = []
      const resolved = hd.getRule(key)
      if (day && resolved) {
        const names = translations(resolved.name, langs)
        if (typeof resolved.name === 'object') {
          names.en = hd.getLanguages().map(l => resolved.name[l]).find(Boolean) ?? names.en
        }
        const id = idFor(key, names.en)
        const matches = byKey.get(key) ?? []
        const substitute = substituteNames(hd, matches.find(h => h.substitute), names, languages)
        next = convert(key, { ...day, type: resolved.type }, id, names, substitute, matches, report, code)
      } else if (day || !previous.length) {
        report.notes.push({ profile: code, rule: key,
          reason: day ? 'upstream excludes type ' + day.type : 'no inherited rule to remove' })
      }
      for (const { id } of previous) {
        if (!next.some(rule => rule.id === id)) level.rules.push({ id, removed: true })
      }
      level.rules.push(...next)
      inherited.set(key, next)
    }
    applyOverrides(level, parent?.rules, inherited, overrides, report)
    for (const rule of level.rules) {
      if (!rule.removed) report.rules[rule.date.kind === 'dateList' ? 'precomputed' : 'converted']++
    }
  }
  return { data: { schemaVersion: 1, dataVersion, source, country: levels.get(cc).level }, report, reference }
}

export function applyOverrides(level, parent, effective, changes, report) {
  for (const { profile, id, replacement, remove, source, issue } of changes) {
    if (profile !== level.code) continue
    const entry = [...effective].find(([, rules]) => rules.some(rule => rule.id === id))
    if (!entry || !source || !issue || !!remove === !!replacement) {
      throw Error('Invalid override for ' + profile + ' ' + id)
    }
    const [key, rules] = entry
    level.rules = level.rules.filter(rule => rule.id !== id)
    const remaining = rules.filter(rule => rule.id !== id)
    report.precomputed = report.precomputed.filter(p => p.profile !== profile || p.id !== id)
    if (replacement) {
      const rule = { ...replacement, id }
      level.rules.push(rule)
      remaining.push(rule)
      if (rule.date.kind === 'dateList') {
        report.precomputed.push({ profile, id, rule: key, reason: 'legal override ' + source })
      }
    } else if (parent?.get(key)?.some(rule => rule.id === id)) {
      level.rules.push({ id, removed: true })
    }
    effective.set(key, remaining)
  }
}
