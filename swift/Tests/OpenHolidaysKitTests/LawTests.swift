import Foundation
import OpenHolidaysKit
import Testing

private struct LawExpectations: Decodable {
    let profile: String
    let years: [String: [[String]]]
}

/// Compares the bundled public holidays with the lists compiled from the laws (tests/law/README.md).
@Test func publicHolidaysMatchTheLaw() throws {
    let engine = try HolidayEngine.bundled()
    let root = sharedTests.appendingPathComponent("law")
    let files = try FileManager.default.subpathsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".json") }
    #expect(!files.isEmpty)
    for file in files {
        let law = try JSONDecoder().decode(
            LawExpectations.self, from: Data(contentsOf: root.appendingPathComponent(file))
        )
        for (key, expected) in law.years {
            let year = try #require(Int(key))
            guard case .available(let holidays) = engine.holidays(year: year, profile: law.profile) else {
                Issue.record("\(law.profile) \(year) is unavailable")
                continue
            }
            let actual = Set(holidays.map(\.date.isoString))
            let dates = Set(expected.map { $0[0] })
            #expect(actual == dates, "\(law.profile) \(year)")
        }
    }
}

@Test func measureBundledLoading() throws {
    let clock = ContinuousClock()
    let all = try clock.measure { _ = try HolidayEngine.bundled() }
    let us = try clock.measure { _ = try HolidayEngine.bundled(countryCodes: ["US"]) }
    print("Bundled loading: all countries \(all), US only \(us)")
}
