import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readdirSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { calendar, countries, occurrences, profiles, read, source, supportedYears } from './reference.js'

export const core = '../../data/core'
const golden = '../../tests/golden'

export function compare(profile, fixture, reference) {
  const counts = new Map()
  function count(date, type, name, amount) {
    const key = JSON.stringify([date, type, name])
    counts.set(key, (counts.get(key) ?? 0) + amount)
  }
  for (const { date, type, name } of reference) count(date, type, name, 1)
  for (const entries of Object.values(fixture.years)) {
    for (const [date, id, type] of entries) count(date, type, fixture.names[id].en, -1)
  }
  const differences = []
  for (const [key, delta] of counts) {
    if (!delta) continue
    const [date, type, name] = JSON.parse(key)
    differences.push({ profile, year: Number(date.slice(0, 4)), date, type, name, delta })
  }
  return differences
}

function checkGolden(cc, fixture) {
  const years = Object.fromEntries(Object.entries(fixture.years).filter(([y]) => y >= 2010 && y <= 2040))
  const ids = new Set(Object.values(years).flat().map(([, id]) => id))
  const names = Object.fromEntries(Object.entries(fixture.names).filter(([id]) => ids.has(id)))
  assert.deepEqual(read(`${golden}/${cc}/${fixture.profile}.json`), { ...fixture, years, names },
    'Stale golden file for ' + fixture.profile)
}

export function parity(cache) {
  const out = mkdtempSync(tmpdir() + '/ohk-')
  const known = read('known-differences.json')
  const unexpected = []
  let total = 0
  let profileYears = 0
  try {
    const paths = countries.map(cc => `${core}/${cc}.json`)
    execFileSync('python3', ['-I', '../generate-fixtures/generate.py', ...paths,
      '--out', out, '--from', '2000', '--to', '2099'])
    for (const cc of countries) {
      const data = read(`${core}/${cc}.json`)
      const years = supportedYears(cc)
      assert.deepEqual(data.source, source)
      assert.deepEqual(data.country.years, years, cc + ' supported range')
      const expected = [...profiles(cc)].map(p => p.code + '.json').sort()
      assert.deepEqual(readdirSync(out + '/' + cc).sort(), expected, cc + ' profile coverage')
      if (!cache) assert.deepEqual(readdirSync(golden + '/' + cc).filter(f => f.endsWith('.json')).sort(), expected)
      for (const file of expected) {
        const fixture = read(`${out}/${cc}/${file}`)
        const profile = fixture.profile
        total++
        profileYears += Object.keys(fixture.years).length
        const reference = cache?.get(profile) ?? occurrences(calendar(profile), years)
        for (const diff of compare(profile, fixture, reference)) {
          const index = known.findIndex(k => k.reason && k.source &&
            Object.entries(diff).every(([key, value]) => k[key] === value))
          if (index < 0) unexpected.push(diff)
          else known.splice(index, 1)
        }
        if (!cache) checkGolden(cc, fixture)
      }
    }
  } finally {
    rmSync(out, { recursive: true, force: true })
  }
  console.log(`${total} profiles, ${profileYears} profile-years, ${unexpected.length} unexplained differences`)
  if (unexpected.length) throw Error(JSON.stringify(unexpected.slice(0, 20), null, 2))
  assert.deepEqual(known, [], 'Unused known differences')
  return { profiles: total, years: 100, profileYears, differences: read('known-differences.json').length }
}
