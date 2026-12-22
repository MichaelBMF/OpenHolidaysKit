public enum HolidayType: String, CaseIterable, Codable, Hashable, Sendable {
    case `public`, bank, school, observance, optional
}

public struct HolidayName: Hashable, Sendable {
    /// Language code -> name, as in the data. Always contains "en".
    public let translations: [String: String]
    /// The name for a language code (for example "de"), using the fallback order:
    /// requested language, the country's primary language, "en", the rule id.
    public func localized(_ languageCode: String) -> String {
        let language = languageCode.prefix { $0 != "-" && $0 != "_" }.lowercased()
        return translations[language] ?? translations[primaryLanguage] ?? translations["en"] ?? fallback
    }

    let primaryLanguage: String
    let fallback: String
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
