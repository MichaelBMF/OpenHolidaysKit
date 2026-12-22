import { copyFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { parseArgs } from 'node:util'
import { countries, pkg, source, version } from './reference.js'
import { importCountry } from './convert.js'
import { core, parity } from './check.js'

const { values: { date } } = parseArgs({ options: { date: { type: 'string' } } })
if (!/^\d{4}-\d\d-\d\d$/.test(date) || !Number.isFinite(Date.parse(date)) ||
    !new Date(date).toISOString().startsWith(date)) {
  throw Error('Pass --date YYYY-MM-DD with a valid calendar date')
}
const dataVersion = date.slice(0, 7).replace('-', '.') + '.0'
const importer = execFileSync('git', ['log', '-1', '--format=%H', '--', '*.js', '*.py',
  'countries.json', 'overrides.json', 'known-differences.json'], { encoding: 'utf8' }).trim()
const sources = '../../data/sources/date-holidays'
const generated = '../../data/generated'
for (const path of [core, sources, generated]) mkdirSync(path, { recursive: true })
const writeJSON = (path, data) => writeFileSync(path, JSON.stringify(data, null, 2) + '\n')

const report = { upstream: { package: 'date-holidays', version }, countries: [] }
const cache = new Map()
for (const cc of countries) {
  const result = importCountry(cc, dataVersion)
  writeJSON(`${core}/${cc}.json`, result.data)
  report.countries.push(result.report)
  for (const [code, entries] of result.reference) cache.set(code, entries)
}
report.parity = parity(cache)
writeJSON(generated + '/import-report.json', report)
const lines = [
  '# Import from date-holidays ' + version, '',
  `${countries.length} countries, ${report.parity.profiles} profiles, ${report.parity.profileYears} profile-years.`,
  `${report.parity.differences} known differences and 0 unexplained differences.`, '',
  '| Country | Years | Profiles | Converted | Precomputed |',
  '| --- | --- | ---: | ---: | ---: |'
]
for (const { code, years, profiles, rules } of report.countries) {
  lines.push(`| ${code} | ${years.from}–${years.to} | ${profiles} | ${rules.converted} | ${rules.precomputed} |`)
}
lines.push('', '## Narrowed ranges', '')
for (const { code, years } of report.countries) {
  if (years.from > 2000 || years.to < 2099) {
    lines.push(`- ${code} supports ${years.from}–${years.to}. Upstream lacks Hijri dates outside this range.`)
  }
}
lines.push('', '## Precomputed rules', '', '| Profile | ID | Upstream rule | Reason |', '| --- | --- | --- | --- |')
for (const { profile, id, rule, reason } of report.countries.flatMap(c => c.precomputed)) {
  lines.push(`| ${profile} | ${id} | \`${rule}\` | ${reason} |`)
}
lines.push('', '## Keys without runtime entries', '')
for (const { profile, rule, reason } of report.countries.flatMap(c => c.notes)) {
  lines.push(`- ${profile} \`${rule}\` — ${reason}`)
}
writeFileSync(generated + '/import-report.md', lines.join('\n') + '\n')
copyFileSync(pkg + '/LICENSE', sources + '/LICENSE')
writeFileSync(sources + '/UPSTREAM.md', `# date-holidays upstream snapshot

- npm package \`date-holidays@${version}\`
- Repository [commenthol/date-holidays](${source.url})
- Upstream tag [v${version}](${source.url}/tree/v${version})
- Import date ${date}
- Importer commit \`${importer}\`

Holiday data by commenthol and contributors, licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
OpenHolidaysKit converts the rules, selects translations and precomputes dates.
The derived country files and real-country golden fixtures share this license.
See the [original license and attributions](LICENSE).
`)
