import Foundation
import OpenHolidaysKit
import Testing

let sharedTests = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("tests")

func exampleData() throws -> Data {
    try Data(contentsOf: sharedTests.appendingPathComponent("fixtures/valid/ZZ.json"))
}

@Test func countryAndRegionMetadata() throws {
    let engine = try HolidayEngine(jsonData: [exampleData()])
    #expect(engine.dataVersion == "2026.12.0")
    let country = try #require(engine.countries().first)
    #expect(country.code == "ZZ")
    #expect(country.languages == ["en"])
    #expect(country.supportedYears == 2000...2099)
    #expect(country.name.localized("DE_at") == "Beispielland")
    #expect(country.source?.name == "OpenHolidaysKit test data")
    #expect(country.source?.url == "https://github.com/MichaelBMF/OpenHolidaysKit")
    #expect(country.source?.license == "CC0-1.0")
    #expect(country.source?.revision == "1")
    let regions = engine.regions(in: "ZZ")
    #expect(regions.map(\.code) == ["ZZ-NO", "ZZ-SO"])
    let north = try #require(regions.first)
    #expect(north.parentCode == "ZZ")
    #expect(!north.isDefault)
    let city = try #require(north.children.first)
    #expect(city.parentCode == "ZZ-NO")
    #expect(city.name.localized("fr") == "North City")
    #expect(city.isDefault)
    #expect(engine.regions(in: "zz").isEmpty)
}

private extension HolidayDataError {
    var caseName: String {
        switch self {
        case .malformedData: "malformedData"
        case .unsupportedSchemaVersion: "unsupportedSchemaVersion"
        case .invalidValue: "invalidValue"
        case .invalidDate: "invalidDate"
        case .yearCrossingRule: "yearCrossingRule"
        case .duplicateRuleID: "duplicateRuleID"
        case .duplicateRegionCode: "duplicateRegionCode"
        case .invalidRegionCode: "invalidRegionCode"
        case .multipleDefaults: "multipleDefaults"
        case .inconsistentDataVersion: "inconsistentDataVersion"
        case .missingBundledData: "missingBundledData"
        }
    }
}

private struct InvalidFixtures: Decodable {
    struct Example: Decodable {
        let files: [String]
        let error: String
    }
    let cases: [Example]
}

@Test func invalidFixtures() throws {
    let folder = sharedTests.appendingPathComponent("fixtures/invalid")
    let data = try Data(contentsOf: folder.appendingPathComponent("expected.json"))
    let fixtures = try JSONDecoder().decode(InvalidFixtures.self, from: data)
    #expect(!fixtures.cases.isEmpty)
    for example in fixtures.cases {
        let files = try example.files.map { try Data(contentsOf: folder.appendingPathComponent($0)) }
        do {
            _ = try HolidayEngine(jsonData: files)
            Issue.record("Accepted invalid input \(example.files)")
        } catch let error as HolidayDataError {
            #expect(error.caseName == example.error, "\(example.files) produced \(error)")
        }
    }
}

private struct Golden: Decodable {
    let profile: String
    let dataVersion: String
    let types: [HolidayType]
    let names: [String: [String: String]]
    let years: [String: [[String]]]
}

@Test func goldenProfiles() throws {
    let example = try HolidayEngine(jsonData: [exampleData()])
    try compareGoldenFiles(example)
    let root = sharedTests.appendingPathComponent("golden")
    let folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        .filter { $0.hasDirectoryPath && $0.lastPathComponent != "ZZ" }
    let core = sharedTests.deletingLastPathComponent().appendingPathComponent("data/core")
    let files = try FileManager.default.contentsOfDirectory(at: core, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "json" }
    if files.isEmpty {
        #expect(folders.isEmpty)
        #expect(throws: HolidayDataError.missingBundledData) { try HolidayEngine.bundled() }
        return
    }

    let engine = try HolidayEngine.bundled()
    let codes = files.map { $0.deletingPathExtension().lastPathComponent }.sorted()
    #expect(engine.countries().map(\.code) == codes)
    #expect(folders.map(\.lastPathComponent).sorted() == codes)
    try compareGoldenFiles(engine)
}

private func compareGoldenFiles(_ engine: HolidayEngine) throws {
    for country in engine.countries() {
        try compareGoldenFiles(engine, country: country)
    }
}

private func compareGoldenFiles(_ engine: HolidayEngine, country: HolidayCountry) throws {
    let folder = sharedTests.appendingPathComponent("golden").appendingPathComponent(country.code)
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "json" }
    func codes(_ regions: [HolidayRegion]) -> [String] {
        regions.flatMap { [$0.code] + codes($0.children) }
    }
    let profiles = [country.code] + codes(engine.regions(in: country.code))
    #expect(files.map { $0.deletingPathExtension().lastPathComponent }.sorted() == profiles.sorted())
    for file in files {
        let golden = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: file))
        #expect(golden.profile == file.deletingPathExtension().lastPathComponent)
        #expect(golden.dataVersion == engine.dataVersion)
        #expect(golden.types.map(\.rawValue) == HolidayType.allCases.map(\.rawValue).sorted())
        let years = (2010...2040).filter(country.supportedYears.contains).map(String.init)
        #expect(golden.years.keys.sorted() == years)
        var seen = Set<String>()
        for (key, expected) in golden.years {
            let year = try #require(Int(key))
            let result = engine.holidays(year: year, profile: golden.profile, types: Set(golden.types))
            guard case .available(let holidays) = result else {
                Issue.record("\(golden.profile) \(year) returned \(result)")
                continue
            }
            let actual = holidays.map { [$0.date.isoString, $0.id, $0.type.rawValue] }
            #expect(actual == expected, "\(golden.profile) \(year)")
            for holiday in holidays {
                seen.insert(holiday.id)
                #expect(holiday.name.translations == golden.names[holiday.id],
                        "\(golden.profile) \(year) \(holiday.id)")
            }
        }
        #expect(seen == Set(golden.names.keys), "\(golden.profile)")
    }
}
