# Rule Language

## Goal

Specify the holiday rule language that both the Swift and the Kotlin implementation evaluate. The
JSON encoding of these rules is defined in [data-schema.md](data-schema.md); this document defines
their meaning.

## Concepts

- **Country**: the root of a data file, identified by an ISO 3166-1 alpha-2 code (`DE`).
- **Subdivision**: a named area inside a country or inside another subdivision. States use their
  ISO 3166-2 code (`DE-BY`); smaller areas append an uppercase suffix to their parent's code
  (`DE-BY-KATH`, `DE-TH-EIC`). Subdivisions nest to any depth; V1 data uses at most two levels.
- **Profile**: the code of a country or of one subdivision. A profile selects which rules apply.
- **Rule**: one holiday definition with an `id`, a date expression, a type, localized names and
  an optional validity.
- **Occurrence**: a rule evaluated for one year yields zero or one occurrence (a date).

All dates are proleptic Gregorian calendar dates without time or time zone.

## Rule Set of a Profile

The rule set of a profile is built top-down:

1. Start with the country's rules.
2. For each subdivision on the path from the country to the profile (outermost first), apply its
   rules: a rule whose `id` already exists in the set **replaces** the inherited rule completely;
   a rule with a new `id` is **added**.

A profile that names a subdivision with children does **not** include any child's rules. Example:
the profile `DE-BY` contains the country rules plus `DE-BY`'s rules, but not `DE-BY-KATH`'s.

There is no removal operation in V1. A subdivision that must drop an inherited holiday overrides
it with a different `type` (for example `observance`), which consumers filtering on `public` then
skip.

## Evaluation of a Year

For a profile and a year:

1. If the profile code is unknown, the result is `unsupportedRegion`.
2. If the year is outside the country's supported `years` range (inclusive), the result is
   `unsupportedYear`.
3. Otherwise every rule in the profile's rule set is evaluated for the year. A rule is skipped
   when its `active` intervals do not contain the year, or when its date expression yields no date
   in that year.
4. Occurrences whose `type` is not in the requested type set are dropped.
5. The result is sorted by date ascending, then by `id` ascending (byte-wise comparison of the
   UTF-8 string). Two different rules may fall on the same date; both are returned.

An occurrence always belongs to the year it was evaluated for. V1 has no expression that moves a
date into another year.

## Date Expressions

| Kind | Parameters | Meaning |
|---|---|---|
| `fixed` | `month`, `day` | That calendar date every year. If the date does not exist in a year (February 29 in a common year), the rule yields no date that year. |
| `easter` | `offset` (days, may be negative) | Western (Gregorian) Easter Sunday of the year plus `offset` days. |
| `oneOff` | `date` (`YYYY-MM-DD`) | That date in its own year only; no date in any other year. |
| `weekdayRelative` | `weekday`, `direction` (`before` or `after`), `nth` (1–5), `month`, `day` | The `nth` occurrence of `weekday` strictly before or strictly after the anchor date `month`-`day` of the year. The anchor date itself never counts. |
| `nthWeekdayInMonth` | `weekday`, `nth` (1–5 or -1), `month` | The `nth` occurrence of `weekday` in that month; `-1` is the last one. If the month has no such occurrence (a fifth Monday), the rule yields no date that year. |

Weekdays are `monday`, `tuesday`, `wednesday`, `thursday`, `friday`, `saturday`, `sunday`.

`weekdayRelative` example: the Day of Repentance and Prayer is `wednesday`, `before`, `nth` 1,
anchor November 23. It always falls between November 16 and 22. If November 23 is itself a
Wednesday, the result is November 16.

A `weekdayRelative` result may leave the anchor's month (but never the year in V1 data; data
validation rejects anchors where that could happen — see data-schema.md).

### Easter

Implementations compute Easter Sunday with the anonymous Gregorian algorithm (Meeus/Jones/Butcher)
using integer arithmetic only. Reference values, which every implementation must reproduce:

| Year | Easter Sunday |
|---|---|
| 2000 | April 23 |
| 2008 | March 23 |
| 2011 | April 24 |
| 2019 | April 21 |
| 2024 | March 31 |
| 2025 | April 20 |
| 2026 | April 5 |
| 2027 | March 28 |
| 2030 | April 21 |
| 2038 | April 25 |
| 2049 | April 18 |
| 2099 | April 12 |

### Weekdays and Date Arithmetic

Implementations must compute weekdays and add day offsets with pure integer arithmetic on the
proleptic Gregorian calendar (for example via a days-since-epoch conversion). They must not use a
platform calendar, locale or time zone, so that every platform returns the same result.

## Validity

`active` is an optional list of inclusive year intervals `{ from, to }`; either bound may be
omitted (open). A rule is active in a year when **any** interval contains the year. A missing
`active` means the rule is active in every supported year. An empty list is invalid.

Example: the Reformation Day became a public holiday in Lower Saxony in 2018:
`active: [{ from: 2018 }]`.

## Types

| Type | Meaning |
|---|---|
| `public` | Statutory public holiday: a non-working day by law. |
| `bank` | Commonly a (partial) day off without a statutory basis, for example December 24 and 31 in Germany. |
| `school` | Schools are closed by law, but it is a working day otherwise. |
| `observance` | Commemorative day; a working day. |
| `optional` | A day off for some groups only, by choice or by contract. |

Consumers choose which types they request. The default request is `public` only.

## Names

Each rule carries localized names keyed by lowercase ISO 639-1 language code. `en` is required.
The display name for a requested language is chosen in this order:

1. the requested language,
2. the country's first language (`languages[0]`),
3. `en`,
4. the rule `id`.

## Non-Goals in V1

- Non-Gregorian calendars (Hebrew, Islamic, Chinese, ...).
- Astronomical rules (equinoxes) and holidays announced ad hoc by governments.
- Observed or substitute days ("if Sunday then Monday"). German holidays have none.
- Partial days and times of day. A half day is expressed through the `bank` type only.
- Removing an inherited rule.
- Rules that move a date into the previous or next year.

## Open Questions

- Which substitute-day expression should V2 add first (for the UK and US)?
- Should V2 support a dedicated "removed" marker instead of overriding with another type?

## Verify

- Every German state and sub-region for 2000–2099 is expressible with the V1 kinds.
- The Easter reference table and the weekdayRelative example above are unit tests in every
  implementation.
- An unknown date expression kind is a data validation error, never silently ignored.
