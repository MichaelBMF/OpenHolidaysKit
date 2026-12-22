/// A Gregorian civil date with no time or time zone.
public struct HolidayDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    static let validYears = 1...9999

    public let year: Int
    public let month: Int
    public let day: Int

    public init?(year: Int, month: Int, day: Int) {
        guard Self.validYears.contains(year), (1...12).contains(month),
              (1...Self.daysInMonth(year, month)).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public init?(isoString: String) {
        var bytes = isoString.utf8.makeIterator()
        func number(_ width: Int) -> Int? {
            var value = 0
            for _ in 0..<width {
                guard let byte = bytes.next(), (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                else { return nil }
                value = value * 10 + Int(byte - UInt8(ascii: "0"))
            }
            return value
        }
        guard let year = number(4), bytes.next() == UInt8(ascii: "-"),
              let month = number(2), bytes.next() == UInt8(ascii: "-"),
              let day = number(2), bytes.next() == nil else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var isoString: String {
        func padded(_ n: Int, width: Int) -> String {
            let digits = String(n)
            return String(repeating: "0", count: width - digits.count) + digits
        }
        return "\(padded(year, width: 4))-\(padded(month, width: 2))-\(padded(day, width: 2))"
    }

    public var description: String { isoString }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let date = Self(isoString: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid Gregorian date")
        }
        self = date
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }

    static func daysInMonth(_ year: Int, _ month: Int) -> Int {
        switch month {
        case 2: year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    var dayOfYear: Int {
        (1..<month).reduce(day) { $0 + Self.daysInMonth(year, $1) }
    }

    /// ISO weekday, Monday = 1 through Sunday = 7.
    public var weekday: Int {
        // January 1 of year 1 was a Monday.
        let y = year - 1
        let elapsed = y * 365 + y / 4 - y / 100 + y / 400 + dayOfYear - 1
        return elapsed % 7 + 1
    }
}

extension HolidayDate {
    // V1 offsets are bounded, so crossing month boundaries takes at most a few iterations.
    func adding(days: Int) -> HolidayDate? {
        var y = year
        var m = month
        var d = day + days
        while d < 1 {
            m -= 1
            if m == 0 {
                m = 12
                y -= 1
            }
            d += Self.daysInMonth(y, m)
        }
        while d > Self.daysInMonth(y, m) {
            d -= Self.daysInMonth(y, m)
            m += 1
            if m == 13 {
                m = 1
                y += 1
            }
        }
        return HolidayDate(year: y, month: m, day: d)
    }

    func relative(to target: Weekday, forward: Bool, nth: Int = 1) -> HolidayDate? {
        let step = forward ? 1 : -1
        let distance = ((target.number - weekday) * step + 6) % 7 + 1
        return adding(days: step * (distance + 7 * (nth - 1)))
    }

    // Meeus/Jones/Butcher, with March and April encoded as consecutive 31-day blocks.
    static func easter(_ year: Int) -> HolidayDate {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - b / 4 - g + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let value = h + l - 7 * m + 114
        return HolidayDate(year: year, month: value / 31, day: value % 31 + 1)!
    }

    // Meeus' Julian Easter followed by the Gregorian correction for this century.
    static func orthodoxEaster(_ year: Int) -> HolidayDate {
        let d = (19 * (year % 19) + 15) % 30
        let e = (2 * (year % 4) + 4 * (year % 7) - d + 34) % 7
        let value = d + e + 114
        let julian = HolidayDate(year: year, month: value / 31, day: value % 31 + 1)!
        return julian.adding(days: year / 100 - year / 400 - 2)!
    }
}
