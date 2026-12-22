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
  "years": {
    "2026": [
      { "date": "2026-01-01", "id": "new-years-day", "type": "public",
        "names": { "de": "Neujahr", "en": "New Year's Day" } }
    ]
  }
}
```

- `types` lists the requested type set (sorted). V1 golden files request all types.
- `years` covers every year from 2000 to 2040, each with the full sorted result.
- `names` holds all translations from the data, not a localized pick.
- Tests compare `date`, `id`, `type` and `names` for every year and fail with profile, year and a
  readable diff.

Regenerate golden files with:

```sh
python3 tools/generate-fixtures/generate.py tests/fixtures/valid/ZZ.json data/core/*.json --out tests/golden
```

## Reference Check

`tools/reference-check/` compares the golden files with the `date-holidays` npm package for the
same profiles and years and writes a report of every difference. Known, explained differences are
listed in `tools/reference-check/known-differences.json` with a reason and a source. The check runs
manually and in data pull requests; it is not a runtime dependency, and no `date-holidays` data is
copied into `data/core`.

## Non-Goals

- Parity tests do not replace unit tests.
- The reference check does not make `date-holidays` authoritative; the law is.

## Verify

- Changing one date in a golden file fails CI.
- Adding a region without a golden file fails CI.
