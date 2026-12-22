# Test and Parity

## Goal

Define how behavior is verified across rule logic, data, Swift and Kotlin.

## Decisions

- Shared files under `tests/` are the compatibility baseline. Swift and Kotlin read the same files
  from the repository (resolved relative to the test source file, not bundled).
- Neither implementation is the reference for the other. Golden files are produced by an
  independent script (`tools/generate-fixtures/`) from `data/core` and checked against an external
  reference (`tools/reference-check/`, see below).

## Test Layers

1. **Unit tests** per rule kind and per API behavior, using `tests/fixtures/valid/ZZ.json` or
   small inline JSON. Required cases: the Easter table and the `weekdayRelative` example from
   rule-language.md, `fixed` February 29, `nthWeekdayInMonth` with `nth` 5 and -1, `oneOff`,
   `active` boundaries (first and last year, open ends, several intervals), override by id,
   unsupported region and year, sort order on equal dates, type filter, name fallback.
2. **Invalid data**: every case in `tests/fixtures/invalid/expected.json` must fail with the listed
   error case. Case names are the Swift `HolidayDataError` case names.
3. **Golden tests**: every file in `tests/golden/<COUNTRY>/<PROFILE>.json` must match the engine
   exactly. `tests/golden/ZZ/` is evaluated with an engine loaded from
   `tests/fixtures/valid/ZZ.json`; every other country with the bundled engine.
4. **Coverage check**: every country and region code in `data/core` has a golden file, and every
   golden file outside `tests/golden/ZZ/` names a profile of the bundled data.
5. **Resource check** (CI): the Swift resource copy equals `data/core`.
6. **Schema check** (CI): every file in `data/core` and `tests/fixtures/valid` validates against
   `data/schema/holidays.schema.json`.

## Golden File Format

```json
{
  "profile": "DE-BY-KATH",
  "dataVersion": "2026.12.0",
  "types": ["bank", "observance", "optional", "public", "school"],
  "names": {
    "new-years-day": { "de": "Neujahr", "en": "New Year's Day" }
  },
  "years": {
    "2026": [["2026-01-01", "new-years-day", "public"]]
  }
}
```

- `types` lists the requested type set (sorted). Golden files request all types.
- `years` covers every year from 2010 to 2040 (within the country's supported range); each entry is
  `[date, id, type]`, in result order.
- `names` maps every `id` that occurs to all its translations from the data.
- Tests compare the full result of every year, including the names, and fail with profile, year
  and a readable diff.

Regenerate golden files with:

```sh
python3 tools/generate-fixtures/generate.py tests/fixtures/valid/ZZ.json data/core/*.json --out tests/golden
```

(The generator's defaults are `--from 2010 --to 2040`.)

## Reference Checks

- **Import parity** (CI-gated): the importer's own check that the generated data reproduces
  `date-holidays` for every profile and every year 2000–2099 (see date-holidays-sync.md).
- **Law check** (manual, per data pull request): `tests/law/<COUNTRY>/` holds hand-written
  expectations taken directly from the holiday laws, for the public holidays of selected profiles
  and years (V1: all German states and sub-regions, 2018–2035), with the legal source per entry.
  A test compares them with the bundled data. A deviation is a data bug (fixed upstream in
  `date-holidays` or by an importer override) or a documented exception.

## Non-Goals

- Parity tests do not replace unit tests.
- `date-holidays` is the data source, not the authority; the law is.

## Verify

- Changing one date in a golden file fails CI.
- Adding a region without a golden file fails CI.
