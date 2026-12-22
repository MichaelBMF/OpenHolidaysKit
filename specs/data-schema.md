# Data Schema

## Goal

Define the JSON data format that both runtime implementations load. The meaning of the rules is
defined in [rule-language.md](rule-language.md).

## Decisions

- Runtime data is JSON in `data/core/`, one file per country, named `<COUNTRY>.json` (for example
  `data/core/DE.json`). V1 files are **generated** by `tools/import-date-holidays/` from the pinned
  `date-holidays` release and must not be edited by hand. They are derived data under CC BY-SA 4.0
  (see `data/LICENSE.md`) and name their source in the `source` field.
- `data/core/` is the single source of truth for runtime data. Implementations bundle a byte-for-byte
  copy (Swift: `swift/Sources/OpenHolidaysKit/Resources/data/`, kept in sync by
  `tools/sync-resources.sh`; CI fails when the copy differs).
- `data/generated/` stays reserved for intermediate import output; nothing from there is bundled.
- The machine-readable schema is `data/schema/holidays.schema.json` (JSON Schema draft 2020-12).
  Implementations additionally enforce the semantic checks listed below, which JSON Schema cannot
  express.
- Runtimes parse no YAML.

## File Format

```json
{
  "schemaVersion": 1,
  "dataVersion": "2026.12.0",
  "source": { "name": "OpenHolidaysKit test data", "url": "https://github.com/MichaelBMF/OpenHolidaysKit",
              "license": "CC0-1.0", "revision": "1" },
  "country": {
    "code": "ZZ",
    "names": { "en": "Example Country", "de": "Beispielland" },
    "languages": ["en"],
    "years": { "from": 2000, "to": 2099 },
    "rules": [
      { "id": "new-years-day", "date": { "kind": "fixed", "month": 1, "day": 1 },
        "type": "public", "names": { "en": "New Year's Day", "de": "Neujahr" } },
      { "id": "new-years-day-substitute", "date": { "kind": "fixed", "month": 1, "day": 1 },
        "type": "public", "names": { "en": "New Year's Day (substitute day)" },
        "shift": { "substituteOnly": true, "cases": [
          { "on": ["saturday"], "direction": "previous", "weekday": "friday" },
          { "on": ["sunday"], "direction": "next", "weekday": "monday" } ] } },
      { "id": "good-friday", "date": { "kind": "easter", "offset": -2 },
        "type": "public", "names": { "en": "Good Friday", "de": "Karfreitag" } },
      { "id": "orthodox-easter", "date": { "kind": "orthodoxEaster", "offset": 0 },
        "type": "observance", "names": { "en": "Orthodox Easter" } },
      { "id": "independence-day", "date": { "kind": "fixed", "month": 7, "day": 4 },
        "type": "public", "names": { "en": "Independence Day" },
        "shift": { "cases": [
          { "on": ["saturday"], "direction": "previous", "weekday": "friday" },
          { "on": ["sunday"], "direction": "next", "weekday": "monday" } ] } },
      { "id": "repentance-day",
        "date": { "kind": "weekdayRelative", "weekday": "wednesday", "direction": "before",
                  "nth": 1, "month": 11, "day": 23 },
        "type": "observance", "names": { "en": "Day of Repentance and Prayer" } },
      { "id": "jubilee-2017", "date": { "kind": "oneOff", "date": "2017-10-31" },
        "type": "public", "names": { "en": "Jubilee Day" } },
      { "id": "feast-of-sacrifice",
        "date": { "kind": "dateList", "dates": ["2006-01-10", "2006-12-31", "2026-05-27"] },
        "type": "public", "names": { "en": "Feast of the Sacrifice" } },
      { "id": "mothers-day",
        "date": { "kind": "nthWeekdayInMonth", "weekday": "sunday", "nth": 2, "month": 5 },
        "type": "observance", "names": { "en": "Mother's Day" } },
      { "id": "christmas-eve", "date": { "kind": "fixed", "month": 12, "day": 24 },
        "type": "bank", "names": { "en": "Christmas Eve" } },
      { "id": "christmas-day", "date": { "kind": "fixed", "month": 12, "day": 25 },
        "type": "public", "names": { "en": "Christmas Day" } },
      { "id": "christmas-day-substitute", "date": { "kind": "fixed", "month": 12, "day": 25 },
        "type": "public", "names": { "en": "Christmas Day (substitute day)" },
        "shift": { "substituteOnly": true, "cases": [
          { "on": ["saturday"], "direction": "next", "weekday": "monday" },
          { "on": ["sunday"], "direction": "next", "weekday": "tuesday" } ] } }
    ],
    "subdivisions": [
      {
        "code": "ZZ-NO",
        "names": { "en": "North" },
        "rules": [
          { "id": "reformation-day", "date": { "kind": "fixed", "month": 10, "day": 31 },
            "type": "public", "names": { "en": "Reformation Day" },
            "active": [{ "from": 2018 }] }
        ],
        "subdivisions": [
          {
            "code": "ZZ-NO-CITY",
            "names": { "en": "North City" },
            "isDefault": true,
            "rules": [
              { "id": "repentance-day",
                "date": { "kind": "weekdayRelative", "weekday": "wednesday",
                          "direction": "before", "nth": 1, "month": 11, "day": 23 },
                "type": "public", "names": { "en": "Day of Repentance and Prayer" } }
            ]
          }
        ]
      },
      {
        "code": "ZZ-SO",
        "names": { "en": "South" },
        "rules": [
          { "id": "christmas-eve", "removed": true }
        ]
      }
    ]
  }
}
```

This example is also the content of `tests/fixtures/valid/ZZ.json`, the shared minimal fixture
for unit tests in every implementation.

### Fields

**Root**

| Field | Type | Required | Notes |
|---|---|---|---|
| `schemaVersion` | integer | yes | Must be `1`. Any other value is rejected. |
| `dataVersion` | string | yes | `YYYY.MM.PATCH`, for example `2026.12.0`. All files loaded into one engine must carry the same value. |
| `source` | object | no | Where the data comes from: `name`, `url`, `license` (SPDX id, for example `CC-BY-SA-4.0`), `revision` (release or commit), all strings and required when `source` is present. |
| `country` | object | yes | See below. |

**Country**

| Field | Type | Required | Notes |
|---|---|---|---|
| `code` | string | yes | `^[A-Z]{2}$`; must equal the file name without `.json` for bundled data. |
| `names` | object | yes | Language code → name; `en` required. |
| `languages` | array of string | yes | At least one ISO 639-1 code; the first one is the primary language for the name fallback. |
| `years` | object | yes | `{ "from": int, "to": int }`, inclusive, `from <= to`, both within 1–9999. |
| `rules` | array | yes | May be empty. |
| `subdivisions` | array | no | Missing means none. |

**Subdivision**

| Field | Type | Required | Notes |
|---|---|---|---|
| `code` | string | yes | `^[A-Z]{2}(-[A-Z0-9]{1,6})+$`; must start with the parent's code followed by `-`. |
| `names` | object | yes | `en` required. |
| `isDefault` | boolean | no | At most one sibling may be `true`. A hint for consumers about which child to preselect; the engine does not apply it. |
| `rules` | array | no | Missing means none. |
| `subdivisions` | array | no | Missing means none. |

**Rule**

| Field | Type | Required | Notes |
|---|---|---|---|
| `id` | string | yes | `^[a-z0-9]+(-[a-z0-9]+)*$`; unique within one rules array. Equal ids across levels mean "override". |
| `date` | object | yes | One of the expressions below; `kind` selects it. |
| `type` | string | yes | `public`, `bank`, `school`, `observance`, `optional`. |
| `names` | object | yes | `en` required. |
| `active` | array | no | Non-empty list of `{ "from"?: int, "to"?: int }`, each with `from <= to` when both are present. |
| `shift` | object | no | `{ "substituteOnly"?: bool, "cases": [ { "on": [weekday...], "direction": "next" or "previous", "weekday": weekday } ] }`. `cases` and every `on` non-empty; a weekday may appear in at most one case. |

**Removal** (only inside a subdivision): `{ "id": "<inherited id>", "removed": true }` with no other
fields. It deletes the inherited rule with that `id` from the profile's rule set.

**Date expressions** (`kind` plus exactly these fields, no others)

| `kind` | Fields |
|---|---|
| `fixed` | `month` 1–12, `day` 1–31 |
| `easter` | `offset` −400…400 |
| `orthodoxEaster` | `offset` −400…400 |
| `oneOff` | `date` string `YYYY-MM-DD` |
| `dateList` | `dates`: non-empty array of `YYYY-MM-DD` strings, strictly ascending |
| `weekdayRelative` | `weekday`, `direction` (`before`/`after`), `nth` 1–5, `month` 1–12, `day` 1–31 |
| `nthWeekdayInMonth` | `weekday`, `nth` 1–5 or −1, `month` 1–12 |

## Semantic Validation

Loading fails with a data error (see [api-contract.md](api-contract.md)) when:

- the JSON is not decodable: invalid JSON, a missing required field, a wrong JSON type, an unknown
  `kind`, `type`, `weekday` or `direction`;
- `schemaVersion` is not `1`;
- a value is out of range or breaks a pattern: month, day, offset, nth, `years` or `active` with
  `from > to`, an empty `active` list, `names` without `en`, empty `languages`, a malformed rule
  `id` or `dataVersion`;
- `fixed` or the anchor of `weekdayRelative` names a date that exists in no year (April 31,
  February 30); February 29 is valid;
- a `weekdayRelative` rule could produce a date in another year. The result lies at most
  `7 * nth` days from the anchor, so the rule is rejected when, for `before`, the anchor's day of
  the year (January 1 = 1) is `<= 7 * nth`, or, for `after`, the number of days from the anchor
  to December 31 is `< 7 * nth`. (Neither value depends on leap years for the anchors concerned.);
- `oneOff.date` or a `dateList` entry is not a valid calendar date (`invalidDate`), or a
  `dateList` is empty, unsorted or has duplicates, or carries a `shift` (`invalidValue`);
- a rule `id` occurs twice in the same `rules` array;
- a removal appears in a country's rules, or names an `id` the subdivision does not inherit
  (`invalidValue`);
- a `shift` has an empty `cases` or `on` list, or a weekday in more than one case (`invalidValue`);
- a country or subdivision code occurs twice across all loaded files, or a subdivision code does
  not start with its parent's code plus `-`;
- more than one sibling subdivision has `isDefault: true`;
- two loaded files carry different `dataVersion` values.

Unknown extra fields are rejected by the JSON Schema check in CI (`additionalProperties: false`);
runtimes may ignore them.

## Non-Goals

- No optimized binary format.
- No runtime YAML.
- No generated runtime data in V1.

## Open Questions

- Should a later version split `data/core` into a data package that is versioned separately from
  the engines?

## Verify

- `tests/fixtures/valid/ZZ.json` validates against the schema and loads in every implementation.
- Each file in `tests/fixtures/invalid/` fails with the error listed for it in
  `tests/fixtures/invalid/expected.json` (see [test-and-parity.md](test-and-parity.md)).
