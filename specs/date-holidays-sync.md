# Import from date-holidays

## Goal

Generate the runtime data in `data/core/` from a pinned release of
[`date-holidays`](https://github.com/commenthol/date-holidays) reproducibly, with every holiday
either expressed as a rule or precomputed, and prove that the result equals `date-holidays`.

## Decisions

- The importer lives in `tools/import-date-holidays/` and runs on Node.js 20 or newer. It depends on
  the `date-holidays` npm package at an **exact** version (no range), locked in
  `package-lock.json`. The release used for V1 is `4.0.1`.
- Raw rules come from the package's `data/holidays.json`; computed reference results come from the
  package's API (`new Holidays(country, state, region).getHolidays(year)`).
- The importer writes:
  - `data/core/<COUNTRY>.json` for every country in `tools/import-date-holidays/countries.json`;
  - `data/sources/date-holidays/UPSTREAM.md` (package name, version, upstream repository, upstream
    git tag or commit, import date, importer commit, license note) and
    `data/sources/date-holidays/LICENSE` (copied unchanged from the package);
  - `data/generated/import-report.json` (machine-readable, see below) and
    `data/generated/import-report.md` (a human summary).
- Generated files are deterministic: running the importer twice on the same inputs produces
  byte-identical output (stable key order, two-space indentation, a trailing newline, no
  timestamps except the import date in `UPSTREAM.md`, which is passed in as an argument).
- `data/core` files are never edited by hand. Corrections go upstream to `date-holidays` or into
  `tools/import-date-holidays/overrides.json` (see below).
- Every file carries `"source": { "name": "date-holidays", "url": "https://github.com/commenthol/date-holidays", "license": "CC-BY-SA-4.0", "revision": "<version>" }`.

## Scope for V1

`countries.json` lists 55 countries:

- Europe (52): AD AL AT BA BE BG BY CH CY CZ DE DK EE ES FI FO FR GB GG GI GR HR HU IE IM IS IT JE
  LI LT LU LV MC MD ME MK MT NL NO PL PT RO RS RU SE SI SJ SK SM UA VA XK
- North America (3): CA MX US

Supported years: 2000–2099 for every country, unless `date-holidays` cannot compute a holiday of
that country for some years; then the importer narrows the country's `years` to the largest
interval containing 2026 for which every holiday is computable, and says so in the report.

## Mapping

### Countries, subdivisions, names

| date-holidays | data/core |
|---|---|
| country `XX` | country `code: "XX"` |
| state `ST` of `XX` | subdivision `XX-ST` |
| region `RG` of state `ST` | subdivision `XX-ST-RG`, child of `XX-ST` |
| `name` / `names` | `names`; always `en` (falls back to the native name), plus `de` when known, plus the country's languages |
| `langs` | `languages` (first entry first) |

Codes that do not match the schema pattern are reported as errors; the importer does not invent
codes. `isDefault` is never set by the importer.

Holiday names are resolved like `date-holidays` does (`_name` references into `names.yaml`, inline
`name`). The importer keeps the languages listed above; others are dropped.

### Rule identity and inheritance

`date-holidays` identifies a day by its **rule key** (for example `easter 60`). A subdivision day
with the same key overrides the inherited one. The importer:

- assigns each rule key, per country, one stable `id`: the slug of its English name at the level
  where the key first appears (`corpus-christi`), with `-2`, `-3`, ... appended on collisions in
  the same country;
- emits a subdivision rule with the inherited key's `id`, so the override semantics carry over;
- maps a day set to `false` to a removal (`{ "id": ..., "removed": true }`);
- resolves `_days` references (a region pulling in the days of another region, such as Augsburg
  pulling in `KATH`) by copying those rules into the referencing subdivision.

### Rule expressions

The importer converts a rule into a V1 expression only when the conversion is exact for every year
of the supported range. Otherwise it **precomputes** the rule (next section).

| date-holidays rule | data/core |
|---|---|
| `MM-DD` | `fixed` |
| `YYYY-MM-DD` | `oneOff` |
| `easter ±N`, `orthodox ±N` | `easter`, `orthodoxEaster` |
| `Nth WEEKDAY in MONTH`, `last WEEKDAY in MONTH` | `nthWeekdayInMonth` |
| `[Nth] WEEKDAY before/after MM-DD` | `weekdayRelative` (when it passes the year-crossing validation) |
| `... since YYYY`, `... prior to YYYY`, both, `active: [{from, to}]` with whole-year bounds | `active` (`prior to YYYY` = `to: YYYY-1`) |
| `X if D1[,D2] then next/previous W [if ...]` | `X` with `shift` (`substituteOnly: false`) |
| `substitutes X if ...` | `X` with `shift` (`substituteOnly: true`) |
| `X and if ...` | two rules: `X`, and `X` with `shift` (`substituteOnly: true`) and the id `<id>-substitute` |
| `type` | `type` (same five values) |
| a time of day (`14:00`) | dropped; the date and `type` stay |

Names of substitute rules are taken from the `date-holidays` output for such a day (for example
"Christmas Day (substitute day)"), in every kept language.

### Precomputed rules

Everything else is precomputed into a `dateList` with the rule's `id`, `type` and names:
Islamic, Hebrew and Chinese calendar dates, equinoxes and solstices, `in even years`,
`every N years`, durations (`P3D`; each day of the span becomes a date), `disable` / `enable`
exceptions, bounds that are not whole years, chained relative rules
(`friday after 4th thursday in November`), and anything the converter does not recognize.

The dates are taken from the `date-holidays` output for the rule's own level (country, state or
region) for every supported year, matched to the rule by the output's `rule` field. A precomputed subdivision rule that overrides an inherited one keeps the
inherited `id`, like any override.

## Import Report

`data/generated/import-report.json`:

```json
{
  "upstream": { "package": "date-holidays", "version": "4.0.1" },
  "countries": [
    {
      "code": "BA",
      "years": { "from": 2000, "to": 2099 },
      "profiles": 14,
      "rules": { "converted": 41, "precomputed": 6 },
      "precomputed": [
        { "profile": "BA", "id": "eid-al-fitr", "rule": "1 Shawwal", "reason": "islamic calendar" }
      ],
      "errors": []
    }
  ],
  "parity": { "profiles": 260, "years": 100, "differences": 0 }
}
```

## Parity Check

After writing the data, the importer (or `npm test` in the tool directory) evaluates every profile
(country, every state, every region) for every supported year with
`tools/generate-fixtures/generate.py` and compares with `date-holidays`:

- `date-holidays` output is normalized to one entry per day (spans expanded), with the date, the
  `type` and the English name;
- the generated output is normalized the same way (English name via the fallback order);
- the two must be equal as multisets per profile and year.

The check fails on any difference not listed in `tools/import-date-holidays/known-differences.json`
(each with profile, year, date, a reason and a source). CI runs the parity check on every pull
request that touches `data/` or `tools/import-date-holidays/`.

## Overrides

`tools/import-date-holidays/overrides.json` corrects `date-holidays` where the law says otherwise,
until upstream is fixed. Each override names the profile, the rule `id`, the change (replace the
generated rule, or remove it), the legal source and the upstream issue. Overridden rules are
listed in `known-differences.json` too, so the parity check stays green.

## Workflow

`.github/workflows/sync-date-holidays.yml` (manual `workflow_dispatch` with the npm version as
input) bumps the pinned version, runs the importer and the checks, and opens a pull request via
`peter-evans/create-pull-request`. It never pushes to `main`.

## Non-Goals

- No runtime dependency on JavaScript.
- No countries outside `countries.json` in V1.
- No school vacations (`date-holidays` has none either).

## Verify

- Running the importer twice yields no diff.
- The parity check reports zero unexplained differences for all 55 countries, 2000–2099.
- The German law check (test-and-parity.md) passes, or every deviation is an override with a source.
