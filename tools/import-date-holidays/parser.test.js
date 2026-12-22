import test from 'node:test'
import assert from 'node:assert/strict'
import { parseRule } from './parser.js'
import { compare } from './check.js'

const fixed = { kind: 'fixed', month: 12, day: 25 }
const base = { date: fixed, type: 'public' }
const cases = [
  { on: ['saturday', 'sunday'], direction: 'next', weekday: 'monday' },
  { on: ['friday'], direction: 'previous', weekday: 'thursday' }
]
const condition = 'if Saturday, Sunday then next Monday if friday then previous thursday'

for (const [key, date] of [
  ['12-25', fixed],
  ['2017-10-31', { kind: 'oneOff', date: '2017-10-31' }],
  ['easter', { kind: 'easter', offset: 0 }],
  ['easter -2', { kind: 'easter', offset: -2 }],
  ['orthodox +9', { kind: 'orthodoxEaster', offset: 9 }],
  ['4th thursday in November', { kind: 'nthWeekdayInMonth', weekday: 'thursday', nth: 4, month: 11 }],
  ['last Monday in May', { kind: 'nthWeekdayInMonth', weekday: 'monday', nth: -1, month: 5 }],
  ['wednesday before 11-23', { kind: 'weekdayRelative', weekday: 'wednesday', direction: 'before',
    nth: 1, month: 11, day: 23 }],
  ['2nd sunday after 05-01', { kind: 'weekdayRelative', weekday: 'sunday', direction: 'after',
    nth: 2, month: 5, day: 1 }]
]) {
  test(key, () => assert.deepEqual(parseRule(key), { rules: [{ date, type: 'public' }] }))
}

test('whole-year bounds are inclusive in V1', () => {
  for (const [suffix, interval] of [
    ['since 2011', { from: 2011 }], ['prior to 2020', { to: 2019 }],
    ['since 2011 and prior to 2020', { from: 2011, to: 2019 }],
    ['since 2011 prior to 2020', { from: 2011, to: 2019 }]
  ]) assert.deepEqual(parseRule('12-25 ' + suffix).rules, [{ ...base, active: [interval] }])
  const active = [{ from: 2001, to: '2011-01-01' }, { from: '2018-01-01' }]
  assert.deepEqual(parseRule('12-25', { active }).rules,
    [{ ...base, active: [{ from: 2001, to: 2010 }, { from: 2018 }] }])
})

test('move, substitute-only and additional substitute', () => {
  const move = { ...base, shift: { substituteOnly: false, cases } }
  const extra = { ...base, shift: { substituteOnly: true, cases } }
  assert.deepEqual(parseRule('12-25 ' + condition).rules, [move])
  assert.deepEqual(parseRule('substitutes 12-25 ' + condition).rules, [extra])
  assert.deepEqual(parseRule('12-25 and ' + condition).rules, [base, extra])
})

test('time of day drops out without changing type', () => {
  for (const type of ['public', 'observance', 'bank', 'optional', 'school']) {
    for (const time of ['14:00', '14:00 if sunday then 00:00']) {
      assert.deepEqual(parseRule('12-25 ' + time, { type }).rules, [{ date: fixed, type }])
    }
  }
})

test('precompute exceptions, partial bounds and unsupported syntax', () => {
  for (const key of ['1 Shawwal', '15 Nisan', 'chinese 01-01', 'march equinox', 'julian 12-25',
    '01-01 in even years', '12-01 every 6 years since 1934', '01-01 P3D',
    'friday after 4th thursday in November', 'sunday before 01-07', '2nd monday after 12-18',
    '01-01 if sunday then next monday if sunday then next friday', 'unknown']) {
    assert.ok(parseRule(key).reason, key)
  }
  for (const options of [{ enable: ['2020-05-01'] }, { disable: ['2021-12-25'] },
    { active: [{ from: '2005-05-05' }] }]) assert.ok(parseRule('12-25', options).reason)
})

test('parity retains multiplicity even for identical entries', () => {
  const entry = ['2026-12-25', 'x', 'public']
  const fixture = { years: { 2026: [entry, entry] }, names: { x: { en: 'Christmas' } } }
  const ref = { date: entry[0], type: entry[2], name: 'Christmas' }
  assert.deepEqual(compare('ZZ', fixture, [ref]), [{ ...ref, profile: 'ZZ', year: 2026, delta: -1 }])
})
