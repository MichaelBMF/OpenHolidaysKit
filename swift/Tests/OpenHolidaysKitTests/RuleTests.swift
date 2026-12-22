import Foundation
import OpenHolidaysKit
import Testing

private func country(_ rules: String, code: String = "AA", years: String = #"{"from":1900,"to":2100}"#) -> Data {
    Data("""
    {"schemaVersion":1,"dataVersion":"2026.12.0","country":{
        "code":"\(code)","languages":["de"],"names":{"en":"Example"},
        "years":\(years),"rules":[\(rules)]
    }}
    """.utf8)
}

private func rule(_ id: String, _ date: String, extra: String = "") -> String {
    """
    {"id":"\(id)","type":"public","names":{"en":"English","de":"Deutsch"},"date":\(date)\(extra)}
    """
}

private func dates(_ engine: HolidayEngine, _ year: Int, _ id: String, profile: String = "AA") -> [String] {
    guard case .available(let holidays) = engine.holidays(
        year: year, profile: profile, types: Set(HolidayType.allCases)
    ) else {
        Issue.record("Unavailable profile \(profile) for \(year)")
        return []
    }
    return holidays.filter { $0.id == id }.map(\.date.isoString)
}

@Test func easterTables() throws {
    let western = rule("west", #"{"kind":"easter","offset":0}"#)
    let eastern = rule("east", #"{"kind":"orthodoxEaster","offset":0}"#)
    let engine = try HolidayEngine(jsonData: [country(western + "," + eastern)])
    let tables = [
        "west": ["2000-04-23", "2008-03-23", "2011-04-24", "2019-04-21", "2024-03-31", "2025-04-20",
                 "2026-04-05", "2027-03-28", "2030-04-21", "2038-04-25", "2049-04-18", "2099-04-12"],
        "east": ["2000-04-30", "2010-04-04", "2021-05-02", "2024-05-05", "2025-04-20",
                 "2026-04-12", "2027-05-02", "2030-04-28", "2099-04-12"]
    ]
    for (id, table) in tables {
        for expected in table {
            let year = try #require(Int(expected.prefix(4)))
            #expect(dates(engine, year, id) == [expected])
        }
    }
}

@Test func recurringAndExplicitDates() throws {
    let rules = [
        rule("leap", #"{"kind":"fixed","month":2,"day":29}"#),
        rule("last", #"{"kind":"nthWeekdayInMonth","weekday":"monday","nth":-1,"month":2}"#),
        rule("fifth", #"{"kind":"nthWeekdayInMonth","weekday":"monday","nth":5,"month":2}"#),
        rule("after", """
            {"kind":"weekdayRelative","weekday":"thursday","direction":"after","nth":2,"month":2,"day":29}
            """)
    ]
    let engine = try HolidayEngine(jsonData: [country(rules.joined(separator: ","))])
    #expect(dates(engine, 2000, "leap") == ["2000-02-29"])
    #expect(dates(engine, 2100, "leap").isEmpty)
    #expect(dates(engine, 2016, "fifth") == ["2016-02-29"])
    #expect(dates(engine, 2017, "fifth").isEmpty)
    #expect(dates(engine, 2017, "last") == ["2017-02-27"])
    #expect(dates(engine, 2024, "after") == ["2024-03-14"])
    #expect(dates(engine, 2025, "after").isEmpty)

    let zz = try HolidayEngine(jsonData: [exampleData()])
    #expect(dates(zz, 2022, "repentance-day", profile: "ZZ") == ["2022-11-16"])
    #expect(dates(zz, 2017, "jubilee-2017", profile: "ZZ") == ["2017-10-31"])
    #expect(dates(zz, 2018, "jubilee-2017", profile: "ZZ").isEmpty)
    #expect(dates(zz, 2006, "feast-of-sacrifice", profile: "ZZ") == ["2006-01-10", "2006-12-31"])
}

@Test func activeIntervalsIncludeBothBounds() throws {
    let extra = #","active":[{"to":2017},{"from":2019,"to":2020},{"from":2022}]"#
    let item = rule("active", #"{"kind":"fixed","month":1,"day":1}"#, extra: extra)
    let engine = try HolidayEngine(jsonData: [country(item)])
    let years = (2016...2023).filter { !dates(engine, $0, "active").isEmpty }
    #expect(years == [2016, 2017, 2019, 2020, 2022, 2023])
}

@Test func movedAndSubstituteHolidays() throws {
    let engine = try HolidayEngine(jsonData: [exampleData()])
    #expect(dates(engine, 2020, "independence-day", profile: "ZZ") == ["2020-07-03"])
    #expect(dates(engine, 2021, "independence-day", profile: "ZZ") == ["2021-07-05"])
    #expect(dates(engine, 2022, "independence-day", profile: "ZZ") == ["2022-07-04"])
    #expect(dates(engine, 2021, "christmas-day", profile: "ZZ") == ["2021-12-25"])
    #expect(dates(engine, 2021, "christmas-day-substitute", profile: "ZZ") == ["2021-12-27"])
    #expect(dates(engine, 2022, "christmas-day-substitute", profile: "ZZ") == ["2022-12-27"])
    #expect(dates(engine, 2023, "christmas-day-substitute", profile: "ZZ").isEmpty)
    #expect(dates(engine, 2021, "new-years-day-substitute", profile: "ZZ") == ["2021-12-31"])
}

@Test func neighboringRuleYearsOutsideSupportedRange() throws {
    let next = rule("next", #"{"kind":"fixed","month":1,"day":1}"#, extra: """
        ,"active":[{"from":2022}],"shift":{"cases":[
            {"on":["saturday"],"direction":"previous","weekday":"friday"}]}
        """)
    let previous = rule("previous", #"{"kind":"fixed","month":12,"day":31}"#, extra: """
        ,"active":[{"to":2020}],"shift":{"cases":[
            {"on":["thursday"],"direction":"next","weekday":"thursday"}]}
        """)
    let engine = try HolidayEngine(jsonData: [
        country(next + "," + previous, years: #"{"from":2021,"to":2021}"#)
    ])
    #expect(dates(engine, 2021, "next") == ["2021-12-31"])
    #expect(dates(engine, 2021, "previous") == ["2021-01-07"])
}

@Test func profileInheritanceIsLocal() throws {
    let engine = try HolidayEngine(jsonData: [exampleData()])
    let date = try #require(HolidayDate(isoString: "2022-11-16"))
    #expect(engine.holidays(on: date, profile: "ZZ-NO") == .available([]))
    let city = engine.holidays(on: date, profile: "ZZ-NO-CITY")
    guard case .available(let holidays) = city else {
        Issue.record("Missing city")
        return
    }
    #expect(holidays.map(\.id) == ["repentance-day"])
    #expect(engine.holidays(on: date, profile: "ZZ-NO-CITY", types: [.observance]) == .available([]))
    #expect(dates(engine, 2022, "reformation-day", profile: "ZZ-NO-CITY") == ["2022-10-31"])
    #expect(dates(engine, 2022, "christmas-eve", profile: "ZZ-SO").isEmpty)
    #expect(dates(engine, 2022, "christmas-eve", profile: "ZZ") == ["2022-12-24"])
}

@Test func queryPrecedenceAndTypes() throws {
    let engine = try HolidayEngine(jsonData: [exampleData()])
    #expect(engine.holidays(year: 1999, profile: "zz", types: []) == .unsupportedRegion)
    #expect(engine.holidays(year: 1999, profile: "ZZ-NO", types: []) == .unsupportedYear)
    #expect(engine.holidays(year: 2100, profile: "ZZ") == .unsupportedYear)
    #expect(engine.holidays(year: 2000, profile: "ZZ", types: []) == .available([]))
    #expect(engine.holidays(year: 2099, profile: "ZZ", types: []) == .available([]))
    let date = try #require(HolidayDate(isoString: "2026-12-24"))
    #expect(engine.holidays(on: date, profile: "ZZ") == .available([]))
    #expect(engine.holidays(on: date, profile: "ZZ-XX") == .unsupportedRegion)
    let banks = engine.holidays(year: 2026, profile: "ZZ", types: [.bank])
    #expect(engine.holidays(on: date, profile: "ZZ", types: [.bank]) == banks)
    guard case .available(let holidays) = banks else {
        Issue.record("Missing bank holidays")
        return
    }
    #expect(holidays.map(\.id) == ["christmas-eve"])
}

@Test func sortingAndLocalizedNames() throws {
    let date = #"{"kind":"fixed","month":3,"day":1}"#
    let data = country(rule("z", date) + "," + rule("a", date))
    let engine = try HolidayEngine(jsonData: [exampleData(), data])
    #expect(engine.countries().map(\.code) == ["AA", "ZZ"])
    let country = try #require(engine.countries().first)
    #expect(country.source == nil)
    #expect(country.name.localized("fr") == "Example")
    guard case .available(let holidays) = engine.holidays(year: 2026, profile: "AA") else {
        Issue.record("Missing holidays")
        return
    }
    #expect(holidays.map(\.id) == ["a", "z"])
    let name = try #require(holidays.first?.name)
    #expect(name.localized("EN-us") == "English")
    #expect(name.localized("de_AT") == "Deutsch")
    #expect(name.localized("fr") == "Deutsch")
    #expect(name != holidays.last?.name)
}

@Test func easterOffsetsCanCrossYears() throws {
    let plus = rule("plus", #"{"kind":"easter","offset":400}"#)
    let minus = rule("minus", #"{"kind":"orthodoxEaster","offset":-400}"#)
    let engine = try HolidayEngine(jsonData: [country(plus + "," + minus)])
    #expect(dates(engine, 2025, "plus") == ["2025-05-05"])
    #expect(dates(engine, 2025, "minus") == ["2025-03-08"])
}

@Test(arguments: ["", "-a", "a-", "a--b", "a_1", "café", "A1"])
func invalidRuleIDs(_ id: String) {
    let item = rule(id, #"{"kind":"fixed","month":1,"day":1}"#)
    #expect(throws: HolidayDataError.invalidValue("id: \(id)")) {
        try HolidayEngine(jsonData: [country(item)])
    }
}

@Test func invalidCountryFilePatterns() throws {
    let example = String(decoding: try exampleData(), as: UTF8.self)
    func replacing(_ original: String, with value: String) -> Data {
        Data(example.replacingOccurrences(of: original, with: value).utf8)
    }
    for version in ["2026.00.1", "2026.13.1", "2026.+1.0", "2026.01.", "2026.01.1.2"] {
        #expect(throws: HolidayDataError.invalidValue("dataVersion")) {
            try HolidayEngine(jsonData: [replacing("2026.12.0", with: version)])
        }
    }
    for code in ["ZZ-", "ZZ-X-", "ZZ-X--Y", "ZZ-1234567", "ZZ-Xy", "ZZ-Ä"] {
        #expect(throws: HolidayDataError.invalidRegionCode(code)) {
            try HolidayEngine(jsonData: [replacing("ZZ-NO", with: code)])
        }
    }
    #expect(throws: HolidayDataError.invalidValue("languages")) {
        try HolidayEngine(jsonData: [replacing(#"["en"]"#, with: #"["EN"]"#)])
    }
    #expect(throws: HolidayDataError.invalidValue("names")) {
        try HolidayEngine(jsonData: [replacing(#""de""#, with: #""deu""#)])
    }
}

@Test func invalidValuesBeyondFixtures() throws {
    #expect(throws: HolidayDataError.invalidRegionCode("Aa")) {
        try HolidayEngine(jsonData: [country("", code: "Aa")])
    }
    #expect(throws: HolidayDataError.invalidValue("jsonData is empty")) {
        try HolidayEngine(jsonData: [])
    }
    let repeatedDate = rule("repeat", #"{"kind":"dateList","dates":["2020-01-01","2020-01-01"]}"#)
    #expect(throws: HolidayDataError.invalidValue("dates")) {
        try HolidayEngine(jsonData: [country(repeatedDate)])
    }
    let null = rule("null", #"{"kind":"fixed","month":1,"day":1}"#, extra: #","active":null"#)
    do {
        _ = try HolidayEngine(jsonData: [country(null)])
        Issue.record("An explicitly null active list must fail decoding")
    } catch HolidayDataError.malformedData {}
}
