# Data Licensing

OpenHolidaysKit separates engine code from holiday data.

## Core Data and Own Fixtures

The hand-maintained runtime data in `data/core/`, the schema in `data/schema/`, and the fixtures
and golden files in `tests/` are dedicated to the public domain under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). They are compiled from the
holiday laws of the respective countries and regions; every data pull request names its legal
sources. They contain no data copied from `date-holidays` or other share-alike sources.

## Imported Data

Imported data keeps the applicable upstream license. Do not copy imported data
into MIT- or CC0-licensed files unless the upstream license explicitly allows that.

## date-holidays Data

YAML snapshots imported from `commenthol/date-holidays` and data generated from
those snapshots are treated as derived data. They must keep attribution and the
applicable upstream data license (CC BY-SA 4.0 as of December 2026). Nothing derived from them is
bundled in the runtime packages.

Every snapshot must include:

- `data/sources/date-holidays/UPSTREAM.md`
- `data/sources/date-holidays/LICENSE`
- attribution notes under `data/attributions/`
