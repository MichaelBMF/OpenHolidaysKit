import test from 'node:test'
import assert from 'node:assert/strict'
import { read } from './reference.js'

function profile(code) {
  const [cc, ...parts] = code.split('-')
  let node = read('../../data/core/' + cc + '.json').country
  for (const part of parts) node = node.subdivisions.find(child => child.code === node.code + '-' + part)
  return node
}

test('Augsburg copies the Catholic override and retains the Bavarian id', () => {
  const assumption = code => profile(code).rules.find(r => r.id === 'assumption')
  assert.equal(assumption('DE-BY').type, 'observance')
  assert.equal(assumption('DE-BY-A').type, 'public')
  assert.deepEqual(assumption('DE-BY-A'), assumption('DE-BY-KATH'))
})

test('an explicit false removes the inherited holiday', () => {
  assert.ok(profile('GB').rules.some(r => r.id === 'easter-monday'))
  assert.deepEqual(profile('GB-SCT').rules.find(r => r.id === 'easter-monday'),
    { id: 'easter-monday', removed: true })
})

test('shift across New Year keeps the translated substitute names', () => {
  const fixture = read('../../tests/golden/US/US.json')
  const id = 'new-years-day-substitute'
  assert.ok(fixture.years[2021].some(([date, key]) => date === '2021-12-31' && key === id))
  assert.equal(fixture.names[id].de, 'Neujahr (Ersatztag)')
})

test('a three-day span expands both occurrences in 2000', () => {
  const rule = profile('BA').rules.find(r => r.id === 'end-of-ramadan-eid-al-fitr')
  assert.deepEqual(rule.date.dates.slice(0, 6), [
    '2000-01-08', '2000-01-09', '2000-01-10', '2000-12-27', '2000-12-28', '2000-12-29'
  ])
})

test('the report accounts for every converted and precomputed rule', () => {
  for (const country of read('../../data/generated/import-report.json').countries) {
    const precomputed = []
    let converted = 0
    function visit(node) {
      for (const rule of node.rules) {
        if (rule.removed) continue
        if (rule.date.kind === 'dateList') precomputed.push([node.code, rule.id])
        else converted++
      }
      for (const child of node.subdivisions ?? []) visit(child)
    }
    visit(profile(country.code))
    assert.deepEqual(country.rules, { converted, precomputed: precomputed.length })
    assert.deepEqual(country.precomputed.map(p => [p.profile, p.id]), precomputed)
  }
})

test('legal overrides replace inherited rules and remove local rules without orphan removals', async () => {
  const { applyOverrides } = await import('./convert.js')
  const inherited = new Map([['01-01', [{ id: 'new-year' }]], ['12-25', [{ id: 'christmas' }]]])
  const local = { id: 'local' }
  const level = { code: 'ZZ-A', rules: [local] }
  const effective = new Map(inherited).set('05-01', [local])
  const evidence = { profile: 'ZZ-A', issue: 'example issue', source: 'example law' }
  const replacement = { date: { kind: 'fixed', month: 1, day: 2 }, type: 'bank', names: { en: 'Holiday' } }
  applyOverrides(level, inherited, effective, [
    { ...evidence, id: 'new-year', replacement },
    { ...evidence, id: 'local', remove: true },
    { ...evidence, id: 'christmas', remove: true }
  ], { precomputed: [] })
  assert.deepEqual(level.rules, [{ ...replacement, id: 'new-year' }, { id: 'christmas', removed: true }])
})
