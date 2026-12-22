import assert from 'node:assert/strict'
import { parity } from './check.js'
import { read } from './reference.js'

assert.deepEqual(parity(), read('../../data/generated/import-report.json').parity)
