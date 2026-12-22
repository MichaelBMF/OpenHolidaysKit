// Optional JSON fields can be omitted, but an explicit null is a type error.
@propertyWrapper
struct Omissible<Value: Decodable & Sendable>: Decodable, Sendable {
    let wrappedValue: Value?

    init(wrappedValue: Value?) {
        self.wrappedValue = wrappedValue
    }

    init(from decoder: Decoder) throws {
        wrappedValue = try Value(from: decoder)
    }
}

extension KeyedDecodingContainer {
    func decode<T>(_ type: Omissible<T>.Type, forKey key: Key) throws -> Omissible<T> {
        guard contains(key) else { return Omissible(wrappedValue: nil) }
        return try Omissible(from: superDecoder(forKey: key))
    }
}

struct CountryFile: Decodable {
    let schemaVersion: Int
    let dataVersion: String
    @Omissible var source: Source?
    let country: Country

    struct Source: Decodable, Sendable {
        let name: String
        let url: String
        let license: String
        let revision: String

        func validated() throws -> HolidayDataSource {
            guard !name.isEmpty, !url.isEmpty, !license.isEmpty, !revision.isEmpty else {
                throw HolidayDataError.invalidValue("source")
            }
            return HolidayDataSource(name: name, url: url, license: license, revision: revision)
        }
    }

    struct Country: Decodable {
        let code: String
        let names: [String: String]
        let languages: [String]
        let years: Years
        let rules: [RuleEntry]
        @Omissible var subdivisions: [Subdivision]?
    }

    struct Years: Decodable {
        let from: Int
        let to: Int
    }

    struct Subdivision: Decodable, Sendable {
        let code: String
        let names: [String: String]
        @Omissible var isDefault: Bool?
        @Omissible var rules: [RuleEntry]?
        @Omissible var subdivisions: [Subdivision]?
    }

    func validatedCountry() throws -> HolidayCountry {
        guard schemaVersion == 1 else { throw HolidayDataError.unsupportedSchemaVersion(schemaVersion) }
        guard dataVersion.wholeMatch(of: /[0-9]{4}\.(0[1-9]|1[0-2])\.[0-9]+/) != nil else {
            throw HolidayDataError.invalidValue("dataVersion")
        }
        guard country.code.wholeMatch(of: /[A-Z]{2}/) != nil else {
            throw HolidayDataError.invalidRegionCode(country.code)
        }
        let languages = country.languages
        guard let primary = languages.first, Set(languages).count == languages.count,
              languages.allSatisfy({ $0.wholeMatch(of: /[a-z]{2}/) != nil }) else {
            throw HolidayDataError.invalidValue("languages")
        }
        let years = country.years
        guard years.from <= years.to, HolidayDate.validYears.contains(years.from),
              HolidayDate.validYears.contains(years.to) else {
            throw HolidayDataError.invalidValue("years")
        }
        return HolidayCountry(
            code: country.code,
            name: try validatedName(country.names, primary: primary, fallback: country.code),
            languages: languages, supportedYears: years.from...years.to, source: try source?.validated()
        )
    }
}

func validatedName(_ names: [String: String], primary: String, fallback: String) throws -> HolidayName {
    guard names["en"] != nil,
          names.allSatisfy({ $0.key.wholeMatch(of: /[a-z]{2}/) != nil && !$0.value.isEmpty }) else {
        throw HolidayDataError.invalidValue("names")
    }
    return HolidayName(translations: names, primaryLanguage: primary, fallback: fallback)
}

struct RuleEntry: Decodable, Sendable {
    let id: String
    let rule: Rule?

    private enum Keys: String, CodingKey {
        case id, removed, date, type, names, active, shift
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: Keys.self)
        id = try fields.decode(String.self, forKey: .id)
        guard id.wholeMatch(of: /[a-z0-9]+(-[a-z0-9]+)*/) != nil else {
            throw HolidayDataError.invalidValue("id: \(id)")
        }
        if fields.contains(.removed) {
            guard try fields.decode(Bool.self, forKey: .removed), fields.allKeys.count == 2 else {
                throw HolidayDataError.invalidValue("removed: \(id)")
            }
            rule = nil
        } else {
            rule = try Rule(from: decoder)
        }
    }
}

struct Rule: Decodable, Sendable {
    let date: DateExpression
    let type: HolidayType
    let names: [String: String]
    @Omissible var active: [Interval]?
    @Omissible var shift: Shift?

    struct Interval: Decodable, Sendable {
        @Omissible var from: Int?
        @Omissible var to: Int?

        func contains(_ year: Int) -> Bool {
            (from ?? year) <= year && year <= (to ?? year)
        }
    }

    func validate(id: String) throws {
        if let active {
            guard !active.isEmpty, active.allSatisfy({ ($0.from ?? Int.min) <= ($0.to ?? Int.max) }) else {
                throw HolidayDataError.invalidValue("active: \(id)")
            }
        }
        if let shift {
            if case .dateList = date { throw HolidayDataError.invalidValue("shift: \(id)") }
            var weekdays = Set<Weekday>()
            guard !shift.cases.isEmpty else { throw HolidayDataError.invalidValue("shift.cases") }
            for item in shift.cases {
                guard !item.on.isEmpty, item.on.allSatisfy({ weekdays.insert($0).inserted }) else {
                    throw HolidayDataError.invalidValue("shift.on: \(id)")
                }
            }
        }
        if case let .relative(anchor, _, direction, nth) = date {
            let remaining = direction == .before ? anchor.dayOfYear - 1 : 366 - anchor.dayOfYear
            guard remaining >= 7 * nth else { throw HolidayDataError.yearCrossingRule(ruleID: id) }
        }
    }
}

struct Shift: Decodable, Sendable {
    @Omissible var substituteOnly: Bool?
    let cases: [Adjustment]

    struct Adjustment: Decodable, Sendable {
        enum Direction: String, Decodable { case previous, next }
        let on: [Weekday]
        let direction: Direction
        let weekday: Weekday
    }
}
