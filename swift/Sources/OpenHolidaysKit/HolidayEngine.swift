import Foundation

/// An immutable collection of validated country files and their resolved holiday profiles.
public struct HolidayEngine: Sendable {
    public let dataVersion: String
    private let loadedCountries: [HolidayCountry]
    private let subdivisions: [String: [HolidayRegion]]
    private let profiles: [String: Profile]

    public init(jsonData: [Data]) throws {
        try self.init(files: jsonData.map { (nil, $0) })
    }

    private init(files: [(code: String?, data: Data)]) throws {
        let decoder = JSONDecoder()
        var countries: [HolidayCountry] = []
        var regions: [String: [HolidayRegion]] = [:]
        var profiles: [String: Profile] = [:]
        var version: String?
        for (code, data) in files {
            let file: CountryFile
            do {
                file = try decoder.decode(CountryFile.self, from: data)
            } catch let error as HolidayDataError {
                throw error
            } catch {
                throw HolidayDataError.malformedData(String(describing: error))
            }
            let country = try file.validatedCountry()
            if let code, code != country.code { throw HolidayDataError.invalidRegionCode(country.code) }
            if let version, version != file.dataVersion { throw HolidayDataError.inconsistentDataVersion }
            version = file.dataVersion
            countries.append(country)
            let root = Profile(years: country.supportedYears, primary: country.languages[0])
            regions[country.code] = try root.register(
                code: country.code, entries: file.country.rules,
                children: file.country.subdivisions ?? [], profiles: &profiles
            )
        }
        guard let version else { throw HolidayDataError.invalidValue("jsonData is empty") }
        self.dataVersion = version
        self.loadedCountries = countries.sorted { $0.code < $1.code }
        self.subdivisions = regions
        self.profiles = profiles
    }

    public func countries() -> [HolidayCountry] { loadedCountries }

    public func regions(in countryCode: String) -> [HolidayRegion] {
        subdivisions[countryCode] ?? []
    }
}

private struct Profile: Sendable {
    let years: ClosedRange<Int>
    let primary: String
    var rules: [String: (rule: Rule, name: HolidayName)] = [:]

    // Start from the parent's value so overrides and removals stay local to this subtree.
    func register(
        code: String, entries: [RuleEntry], children: [CountryFile.Subdivision],
        profiles: inout [String: Profile]
    ) throws -> [HolidayRegion] {
        guard profiles[code] == nil else { throw HolidayDataError.duplicateRegionCode(code) }
        var profile = self
        var ids = Set<String>()
        for entry in entries {
            let id = entry.id
            guard ids.insert(id).inserted else { throw HolidayDataError.duplicateRuleID(id) }
            if let rule = entry.rule {
                try rule.validate(id: id)
                let name = try validatedName(rule.names, primary: primary, fallback: id)
                profile.rules[id] = (rule, name)
            } else {
                guard rules[id] != nil else { throw HolidayDataError.invalidValue("removed: \(id)") }
                profile.rules[id] = nil
            }
        }
        profiles[code] = profile
        guard children.filter({ $0.isDefault == true }).count <= 1 else {
            throw HolidayDataError.multipleDefaults(parentCode: code)
        }
        return try children.map { child in
            guard child.code.hasPrefix(code + "-"),
                  child.code.wholeMatch(of: /[A-Z]{2}(-[A-Z0-9]{1,6})+/) != nil else {
                throw HolidayDataError.invalidRegionCode(child.code)
            }
            let name = try validatedName(child.names, primary: primary, fallback: child.code)
            let descendants = try profile.register(
                code: child.code, entries: child.rules ?? [],
                children: child.subdivisions ?? [], profiles: &profiles
            )
            return HolidayRegion(code: child.code, name: name, parentCode: code,
                                 isDefault: child.isDefault ?? false, children: descendants)
        }
    }
}

extension HolidayEngine {
    public func holidays(
        year: Int, profile: String, types: Set<HolidayType> = [.public]
    ) -> HolidayResult {
        guard let resolved = profiles[profile] else { return .unsupportedRegion }
        guard resolved.years.contains(year) else { return .unsupportedYear }

        let ruleYears = ((year - 1)...(year + 1)).clamped(to: HolidayDate.validYears)
        var holidays: [Holiday] = []
        for (id, entry) in resolved.rules where types.contains(entry.rule.type) {
            let rule = entry.rule
            // Only the result year is constrained by the country's supported range.
            for ruleYear in ruleYears {
                if let active = rule.active, !active.contains(where: { $0.contains(ruleYear) }) { continue }
                for original in rule.date.dates(in: ruleYear) {
                    var date = original
                    if let shift = rule.shift {
                        guard let shifted = shift.apply(to: original) else { continue }
                        date = shifted
                    }
                    if date.year == year {
                        holidays.append(Holiday(date: date, id: id, type: rule.type, name: entry.name))
                    }
                }
            }
        }
        holidays.sort {
            $0.date == $1.date ? $0.id.utf8.lexicographicallyPrecedes($1.id.utf8) : $0.date < $1.date
        }
        return .available(holidays)
    }

    public func holidays(
        on date: HolidayDate, profile: String, types: Set<HolidayType> = [.public]
    ) -> HolidayResult {
        let result = holidays(year: date.year, profile: profile, types: types)
        guard case .available(let holidays) = result else { return result }
        return .available(holidays.filter { $0.date == date })
    }
}

extension HolidayEngine {
    /// Loads the country files shipped with this package, checking their filenames.
    public static func bundled() throws -> HolidayEngine {
        let resources = Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: "data") ?? []
        guard !resources.isEmpty else { throw HolidayDataError.missingBundledData }
        let files = try resources.map { resource in
            let url = resource as URL
            return (url.deletingPathExtension().lastPathComponent, try Data(contentsOf: url))
        }
        return try HolidayEngine(files: files)
    }
}
