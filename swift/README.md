# OpenHolidaysKit for Swift

Add the repository root as a Swift package dependency and link the `OpenHolidaysKit` product.
The library uses Swift 6, runs offline and has no package dependencies.
See the [platform requirements](../specs/compatibility.md) and [public API](../specs/api-contract.md).

## Query a profile

This example loads the [sample country](../tests/fixtures/valid/ZZ.json) from the repository root.
Each input must be a complete [V1 country file](../specs/data-schema.md) with the same data version.

```swift
import Foundation
import OpenHolidaysKit

let file = URL(fileURLWithPath: "tests/fixtures/valid/ZZ.json")
let engine = try HolidayEngine(jsonData: [Data(contentsOf: file)])

switch engine.holidays(year: 2026, profile: "ZZ-NO") {
case .available(let holidays):
    for holiday in holidays {
        print(holiday.date, holiday.name.localized("de-AT"))
    }
case .unsupportedRegion:
    print("Unknown profile")
case .unsupportedYear:
    print("Year outside the supported range")
}
```

Queries return public holidays by default. Pass `types: Set(HolidayType.allCases)` to include
every type, or use `holidays(on:profile:types:)` for a single day. Profile codes are case-sensitive.
Use `countries()` and `regions(in:)` to discover available profiles.

## Bundled data

Once country files are available, use `try HolidayEngine.bundled()`. It throws
`HolidayDataError.missingBundledData` while the package has no country files.
Each country's optional `source` describes its attribution and license.
[Data licensing](../data/LICENSE.md) is separate from the MIT license for the engine.

Run `tools/sync-resources.sh` after regenerating `data/core/*.json`. From the repository root,
run `swift build` and `swift test` to check the package against the shared fixtures.
