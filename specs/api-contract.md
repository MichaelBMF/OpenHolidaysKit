# API Contract

## Goal

Define the public API of the engines. The Swift API below is normative for the Swift package.
The Kotlin library mirrors it semantically (same operations, same results, same error cases);
names may follow Kotlin conventions.

## Decisions

- Holidays are local dates without time or time zone (`HolidayDate`).
- The engine works offline on bundled or injected data; it never touches the network.
- Unknown regions and years are explicit results, never a silent empty list.
- Results are sorted by date, then by rule `id` (see [rule-language.md](rule-language.md)).
- Localized names use the fallback order from rule-language.md.
- Every public type is a value type (or an enum) and `Sendable`.
- The library has no third-party dependencies. It may use Foundation only for `Data`,
  `JSONDecoder` and `Bundle`.

## Swift API

```swift
import Foundation

public struct HolidayDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Nil when the date does not exist in the proleptic Gregorian calendar.
    public init?(year: Int, month: Int, day: Int)
    /// Parses `YYYY-MM-DD`; nil when malformed or not a valid date.
    public init?(isoString: String)

    /// `YYYY-MM-DD`, zero-padded.
    public var isoString: String { get }
    /// ISO weekday: 1 = Monday ... 7 = Sunday.
    public var weekday: Int { get }
    /// `description` == `isoString`.
    public var description: String { get }
    /// Codable as the single string `isoString`.
}

public enum HolidayType: String, CaseIterable, Codable, Hashable, Sendable {
    case `public`, bank, school, observance, optional
}

public struct HolidayName: Hashable, Sendable {
    /// Language code -> name, as in the data. Always contains "en".
    public let translations: [String: String]
    /// The name for a language code (for example "de"), using the fallback order:
    /// requested language, the country's primary language, "en", the rule id.
    public func localized(_ languageCode: String) -> String
}

public struct Holiday: Hashable, Sendable {
    public let date: HolidayDate
    /// The rule id, for example "ascension-day".
    public let id: String
    public let type: HolidayType
    public let name: HolidayName
}

public struct HolidayCountry: Hashable, Sendable {
    public let code: String              // "DE"
    public let name: HolidayName
    public let languages: [String]       // ["de"]
    public let supportedYears: ClosedRange<Int>
    /// Where the data comes from, for attribution. Nil when the file names no source.
    public let source: HolidayDataSource?
}

public struct HolidayDataSource: Hashable, Sendable {
    public let name: String              // "date-holidays"
    public let url: String               // "https://github.com/commenthol/date-holidays"
    public let license: String           // SPDX id, "CC-BY-SA-4.0"
    public let revision: String          // "4.0.1"
}

public struct HolidayRegion: Hashable, Sendable {
    public let code: String              // "DE-BY-KATH"
    public let name: HolidayName
    public let parentCode: String        // "DE-BY"; the country code for states
    public let isDefault: Bool
    public let children: [HolidayRegion] // in data order
}

public enum HolidayResult: Hashable, Sendable {
    case available([Holiday])
    case unsupportedRegion
    case unsupportedYear
}

public enum HolidayDataError: Error, Hashable, Sendable {
    case malformedData(String)                 // decoding failed; message for humans
    case unsupportedSchemaVersion(Int)
    case invalidValue(String)                  // range or pattern violation; message names the field
    case invalidDate(String)                   // the offending date expression or string
    case yearCrossingRule(ruleID: String)
    case duplicateRuleID(String)
    case duplicateRegionCode(String)
    case invalidRegionCode(String)
    case multipleDefaults(parentCode: String)
    case inconsistentDataVersion
    case missingBundledData                    // only from bundled()
}

public struct HolidayEngine: Sendable {
    /// Loads every country file bundled with the package (Resources/data/*.json).
    public static func bundled() throws -> HolidayEngine
    /// Loads only the bundled files of these countries.
    public static func bundled(countryCodes: Set<String>) throws -> HolidayEngine
    /// The codes of all bundled countries, sorted, without reading the files.
    public static func bundledCountryCodes() -> [String]
    /// Loads the given country files (each one complete JSON document). Order does not matter.
    public init(jsonData: [Data]) throws

    /// The shared `dataVersion` of the loaded files.
    public var dataVersion: String { get }

    /// All loaded countries, sorted by code.
    public func countries() -> [HolidayCountry]
    /// The top-level subdivisions of a country (with nested children), in data order.
    /// Empty for an unknown country or a country without subdivisions.
    public func regions(in countryCode: String) -> [HolidayRegion]

    /// Holidays of `year` for a profile (a country or subdivision code).
    public func holidays(year: Int, profile: String,
                         types: Set<HolidayType> = [.public]) -> HolidayResult
    /// Holidays on one date for a profile; `.available([])` when there is none.
    public func holidays(on date: HolidayDate, profile: String,
                         types: Set<HolidayType> = [.public]) -> HolidayResult
}
```

### Behavior

- `holidays(year:profile:types:)` follows the evaluation order in rule-language.md: unknown
  profile → `.unsupportedRegion`, then year outside the country's range → `.unsupportedYear`.
- An empty `types` set yields `.available([])` for a supported profile and year.
- `holidays(on:profile:types:)` equals `holidays(year: date.year, ...)` filtered to that date.
- A `HolidayName` carries (non-public) the country's primary language and a fallback text: the
  rule `id` for holidays, the code for countries and regions. Two names are equal when all three
  parts are equal.
- `HolidayName.localized(_:)` compares language codes case-insensitively and ignores a region
  suffix (`de-AT`, `de_AT` → `de`).
- Loading validates the data completely (data-schema.md, "Semantic Validation") before the
  initializer returns. When a file has several problems, which error is thrown is unspecified;
  each invalid fixture has exactly one problem.
- Profile codes are case-sensitive and exact.
- `HolidayDate` accepts the years 1–9999.
- `HolidayEngine(jsonData: [])` throws `invalidValue`; only `bundled()` throws `missingBundledData`.
- Implementations decode a removal (`{ "id", "removed": true }`) in any rules array; a removal in a
  country's rules is `invalidValue`, not `malformedData`.
- Engines may evaluate lazily or cache; results must not differ.
- `bundled(countryCodes:)` reads no other country's file and throws `missingBundledData` when the
  set is empty or a code has no bundled file. Its results equal those of `bundled()` for the loaded
  countries.
- `bundledCountryCodes()` is empty when no data is bundled.

### Error Mapping

| Data problem (data-schema.md) | Error case |
|---|---|
| not decodable, missing field, wrong type, unknown `kind` / `type` / `weekday` / `direction` | `malformedData` |
| `schemaVersion` ≠ 1 | `unsupportedSchemaVersion` |
| range or pattern violation (except codes), invalid removal, invalid `shift` | `invalidValue` |
| date that exists in no year, invalid `oneOff` date | `invalidDate` |
| `weekdayRelative` could leave the year | `yearCrossingRule` |
| duplicate rule id in one rules array | `duplicateRuleID` |
| duplicate country or subdivision code across loaded files | `duplicateRegionCode` |
| malformed country or subdivision code, subdivision code not prefixed by its parent's code, bundled file name that differs from its country code | `invalidRegionCode` |
| more than one `isDefault` sibling | `multipleDefaults` |
| different `dataVersion` values | `inconsistentDataVersion` |

The shared fixtures in `tests/fixtures/invalid/` name these cases by their Swift case name.

## Loading Cost

Applications load one country at launch, so `bundled(countryCodes:)` with one country must stay
cheap: at most 20 ms for the largest file (`US`) in a release build on a CI runner.

## Non-Goals

- No network API, no UI models, no application-specific adapters.
- No raw rule metadata in the public API in V1.
- No provider-specific holiday types.

## Open Questions

- Should V2 expose the rules (for example "every year on 08-15") for display?

## Verify

- Swift and Kotlin golden outputs are identical after normalization (test-and-parity.md).
- Each invalid fixture fails with its listed error case in both implementations.
- The name fallback is unit-tested with a requested language that is missing.
