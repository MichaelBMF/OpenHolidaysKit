import Foundation
import OpenHolidaysKit
import Testing

@Test func gregorianDates() throws {
    let first = try #require(HolidayDate(year: 1, month: 1, day: 1))
    #expect(first.description == "0001-01-01")
    #expect(first.weekday == 1)
    let leapDay = try #require(HolidayDate(isoString: "2000-02-29"))
    #expect(leapDay.weekday == 2)
    #expect(first < leapDay)
    #expect(HolidayDate(isoString: "2026-04-05")?.weekday == 7)
    let json = Data(#""2000-02-29""#.utf8)
    #expect(try JSONEncoder().encode(leapDay) == json)
    #expect(try JSONDecoder().decode(HolidayDate.self, from: json) == leapDay)
}

@Test(arguments: ["1900-02-29", "2026-04-31", "2026-2-01", "2026-01-00", "2026-13-01",
                  "2026/01/01", "2026-01-01 ", "0000-01-01", "+001-01-01", "2026-01-0a"])
func invalidISODate(_ text: String) {
    #expect(HolidayDate(isoString: text) == nil)
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(HolidayDate.self, from: JSONEncoder().encode(text))
    }
}
