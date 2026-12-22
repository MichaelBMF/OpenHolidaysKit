# Data Licensing

OpenHolidaysKit separates engine code from holiday data.

## Runtime Data (`data/core/`)

The runtime data in `data/core/` is generated from the `date-holidays` project by
`tools/import-date-holidays/`. It is derived from data licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) and is therefore distributed under
CC BY-SA 4.0 as well, with attribution to `date-holidays` (commenthol and contributors). The
upstream release, license copy and attribution are recorded in `data/sources/date-holidays/`.

Apps that bundle this data must show the attribution, for example: "Holiday data: date-holidays
(https://github.com/commenthol/date-holidays), CC BY-SA 4.0". Each data file names its source in its
`source` field, and the engines expose it (`HolidayCountry.source`).

## Own Fixtures

The schema in `data/schema/`, the synthetic fixtures in `tests/fixtures/`, the golden files for the
test country `ZZ`, and the law expectations in `tests/law/` are dedicated to the public domain under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Golden files for real countries are
generated from `data/core` and share its license.

## Imported Snapshots

Files under `data/sources/` keep their upstream license. Do not copy imported data into MIT- or
CC0-licensed files.
