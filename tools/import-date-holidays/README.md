# Importing date-holidays

Run these commands from this directory in a Git checkout. Use Node.js 20+ and
Python 3.10+ with `jsonschema` installed in the active environment. CI uses Node 26
because the upstream 4.0.1 package declares that minimum. npm may warn on older
Node releases.

```sh
python3 -m venv ../../.tmp/venv
. ../../.tmp/venv/bin/activate
python3 -m pip install jsonschema==4.26.0
npm ci
npm run import -- --date 2026-12-22
npm run golden
npm test
```

The date sets the attribution date and the monthly data version (`YYYY.MM.0`).
The importer records the last Git commit that changed the importer source.
Commit importer changes before generating a snapshot. Running the same commands
again with the same inputs should leave the checkout clean.

## Conversion

Country and subdivision keys come from the locked package's `data/holidays.json`.
The importer resolves `_days` at each level and uses the public `getRule` API for
merged names and types. It collapses regional language tags to their two-letter
language codes in upstream order. English fallback follows each profile's own
language preference. Substitutes use translated API output.

The Python fixture evaluator checks candidate expressions over the supported
years. An inexact expression becomes a sorted date list. For inherited keys,
a subdivision can change the name fallback or suppress duplicates, even without
an explicit override. The importer records those changes at the subdivision.
Keys with no output cannot form a nonempty date list. The report lists them and
the importer removes any inherited occurrences.

The API's local date is the first day of a span. A duration of N days yields N
consecutive civil dates, independent of DST or sunset offsets. The importer probes
the upstream Hijri calendar to detect silent gaps and limits the whole country
to the contiguous interval around 2026. See the [report](../../data/generated/import-report.md)
for the supported ranges, precomputed rules and omissions.

## Checks and exceptions

`npm test` validates the schema, checks semantic constraints and invalid fixtures,
and runs the independent generator with `python3 -I` for 2000–2099. It checks all
imported golden files for 2010–2040 and compares the full supported range against
fresh upstream results, counting duplicate dates, types and English names.

Use `overrides.json` only for documented corrections. Each entry needs `profile`,
`id`, a legal `source`, an upstream `issue`, and either `remove: true` or a complete
`replacement` rule. Record every resulting multiset difference in
`known-differences.json` with `profile`, `year`, `date`, `type`, `name`, `delta`
(upstream count minus generated count), `reason` and `source`. A changed name
requires two entries. Unexplained or stale differences fail the check.
