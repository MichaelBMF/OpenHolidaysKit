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
- **Occurrence**: a rule evaluated for one year yields zero or one occurrence (a date); only a
  `dateList` rule can yield several.

All dates are proleptic Gregorian calendar dates without time or time zone.

## Rule Set of a Profile

The rule set of a profile is built top-down:

1. Start with the country's rules.
2. For each subdivision on the path from the country to the profile (outermost first), apply its
   rules in order: a rule whose `id` already exists in the set **replaces** the inherited rule
   completely; a rule with a new `id` is **added**; a **removal** (`{ "id": ..., "removed": true }`)
   deletes the inherited rule with that `id`.

A profile that names a subdivision with children does **not** include any child's rules. Example:
the profile `DE-BY` contains the country rules plus `DE-BY`'s rules, but not `DE-BY-KATH`'s.

A removal is only valid in a subdivision, and only for an `id` that the subdivision inherits.

## Evaluation of a Year

For a profile and a year:

1. If the profile code is unknown, the result is `unsupportedRegion`.
2. If the year is outside the country's supported `years` range (inclusive), the result is
   `unsupportedYear`.
3. Otherwise every rule in the profile's rule set is evaluated for the **previous, the requested
   and the next year** (a rule's "rule year"). A rule is skipped for a rule year when its `active`
   intervals do not contain that rule year, or when its date expression (after `shift`) yields no
   date. Only occurrences whose date lies in the requested year are kept. This is how a holiday
   shifted across New Year (January 1 on a Saturday, observed on Friday, December 31) is reported
   in the year of its date. The supported range limits only the requested year: a neighboring rule
   year outside the range still contributes its dates.
4. Occurrences whose `type` is not in the requested type set are dropped.
5. The result is sorted by date ascending, then by `id` ascending (byte-wise comparison of the
   UTF-8 string). Two different rules may fall on the same date; both are returned. The pair
   (date, `id`) is unique within a result; an `id` alone need not be.

## Date Expressions

| Kind | Parameters | Meaning |
|---|---|---|
| `fixed` | `month`, `day` | That calendar date every year. If the date does not exist in a year (February 29 in a common year), the rule yields no date that year. |
| `easter` | `offset` (days, may be negative) | Western (Gregorian) Easter Sunday of the year plus `offset` days. |
| `orthodoxEaster` | `offset` (days, may be negative) | Orthodox Easter Sunday of the year, as a Gregorian date, plus `offset` days. |
| `oneOff` | `date` (`YYYY-MM-DD`) | That date in its own year only; no date in any other year. |
| `dateList` | `dates` (sorted list of `YYYY-MM-DD`) | Every listed date that lies in the rule year; none in other years. Used for precomputed holidays (Islamic, Hebrew, multi-day, or exceptions announced per year). A `dateList` rule takes no `shift`. |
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

### Orthodox Easter

Implementations compute the Julian Easter date with Meeus' Julian algorithm and convert it to the
Gregorian calendar by adding `year / 100 - year / 400 - 2` days (integer division; 13 days for
1900–2099). Reference values:

| Year | Orthodox Easter Sunday (Gregorian) |
|---|---|
| 2000 | April 30 |
| 2010 | April 4 |
| 2021 | May 2 |
| 2024 | May 5 |
| 2025 | April 20 |
| 2026 | April 12 |
| 2027 | May 2 |
| 2030 | April 28 |
| 2099 | April 12 |

### Shift (Observed and Substitute Days)

A rule may carry a `shift` that depends on the weekday of the date its expression yields (the
"original date"):

- `cases` is a list of `{ on: [weekdays], direction: next | previous, weekday }`. The first case
  whose `on` contains the original date's weekday applies. The shifted date is the first date
  strictly after (`next`) or strictly before (`previous`) the original date that falls on
  `weekday`.
- `substituteOnly: false` (default) **moves** the holiday: the occurrence is the shifted date when
  a case applies, otherwise the original date. Example: "if Sunday then next Monday".
- `substituteOnly: true` describes a **substitute day only**: the occurrence is the shifted date
  when a case applies, otherwise there is no occurrence. Data keeps the holiday itself as a second,
  unshifted rule. Example (UK): Christmas Day on December 25, and the rule
  `christmas-day-substitute` with cases Saturday → next Monday, Sunday → next Tuesday.

A shift never looks at other holidays; data expresses chains explicitly (as the UK example does).
`active` is evaluated against the rule year, not the shifted date's year.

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

- Non-Gregorian calendars (Hebrew, Islamic, Chinese, ...), astronomical rules (equinoxes), and
  holidays announced ad hoc by governments. The importer precomputes such holidays as `oneOff`
  rules (see [date-holidays-sync.md](date-holidays-sync.md)).
- Shifts that depend on other holidays ("next working day").
- Partial days and times of day. A half day keeps its whole date; its `type` (often `bank` or
  `optional`) says what kind of day it is.

## Open Questions

- Should a later version evaluate Islamic and Hebrew dates in the engine instead of precomputing
  them?

## Verify

- The Easter and Orthodox Easter tables, the `weekdayRelative` example and the shift examples are
  unit tests in every implementation.
- The importer reproduces `date-holidays` for every imported profile and year (see
  date-holidays-sync.md).
- An unknown date expression kind is a data validation error, never silently ignored.
