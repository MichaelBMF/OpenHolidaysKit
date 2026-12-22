enum Weekday: String, Decodable, CaseIterable, Sendable {
    case monday, tuesday, wednesday, thursday, friday, saturday, sunday

    var number: Int { Self.allCases.firstIndex(of: self)! + 1 }
}

enum DateExpression: Decodable, Sendable {
    enum Direction: String, Decodable { case before, after }

    // Recurring month/day pairs use a leap year so February 29 is representable.
    case fixed(HolidayDate)
    case easter(offset: Int)
    case orthodoxEaster(offset: Int)
    case oneOff(HolidayDate)
    case dateList([HolidayDate])
    case relative(HolidayDate, Weekday, Direction, Int)
    case inMonth(Int, Weekday, Int)

    private enum Kind: String, Decodable {
        case fixed, easter, orthodoxEaster, oneOff, dateList, weekdayRelative, nthWeekdayInMonth
    }

    private enum Keys: String, CodingKey {
        case kind, month, day, offset, date, dates, weekday, direction, nth
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: Keys.self)
        func integer(_ key: Keys, in range: ClosedRange<Int>) throws -> Int {
            let value = try fields.decode(Int.self, forKey: key)
            guard range.contains(value) else { throw HolidayDataError.invalidValue(key.rawValue) }
            return value
        }
        func anchor() throws -> HolidayDate {
            let month = try integer(.month, in: 1...12)
            let day = try integer(.day, in: 1...31)
            guard let date = HolidayDate(year: 2000, month: month, day: day) else {
                throw HolidayDataError.invalidDate("month \(month), day \(day)")
            }
            return date
        }
        func parse(_ text: String) throws -> HolidayDate {
            guard let date = HolidayDate(isoString: text) else { throw HolidayDataError.invalidDate(text) }
            return date
        }

        switch try fields.decode(Kind.self, forKey: .kind) {
        case .fixed:
            self = .fixed(try anchor())
        case .easter:
            self = .easter(offset: try integer(.offset, in: -400...400))
        case .orthodoxEaster:
            self = .orthodoxEaster(offset: try integer(.offset, in: -400...400))
        case .oneOff:
            self = .oneOff(try parse(fields.decode(String.self, forKey: .date)))
        case .dateList:
            let dates = try fields.decode([String].self, forKey: .dates).map(parse)
            guard !dates.isEmpty, zip(dates, dates.dropFirst()).allSatisfy(<) else {
                throw HolidayDataError.invalidValue("dates")
            }
            self = .dateList(dates)
        case .weekdayRelative:
            self = try .relative(anchor(), fields.decode(Weekday.self, forKey: .weekday),
                                 fields.decode(Direction.self, forKey: .direction), integer(.nth, in: 1...5))
        case .nthWeekdayInMonth:
            let nth = try integer(.nth, in: -1...5)
            guard nth != 0 else { throw HolidayDataError.invalidValue("nth") }
            self = try .inMonth(integer(.month, in: 1...12), fields.decode(Weekday.self, forKey: .weekday), nth)
        }
    }
}

extension DateExpression {
    func dates(in year: Int) -> [HolidayDate] {
        let date: HolidayDate?
        switch self {
        case .fixed(let anchor):
            date = HolidayDate(year: year, month: anchor.month, day: anchor.day)
        case .easter(let offset):
            date = HolidayDate.easter(year).adding(days: offset)
        case .orthodoxEaster(let offset):
            date = HolidayDate.orthodoxEaster(year).adding(days: offset)
        case .oneOff(let single):
            date = single.year == year ? single : nil
        case .dateList(let dates):
            return dates.filter { $0.year == year }
        case let .relative(anchor, weekday, direction, nth):
            let start = HolidayDate(year: year, month: anchor.month, day: anchor.day)
            date = start?.relative(to: weekday, forward: direction == .after, nth: nth)
        case let .inMonth(month, weekday, nth):
            let edge = nth == -1 ? HolidayDate.daysInMonth(year, month) : 1
            let start = HolidayDate(year: year, month: month, day: edge)!
            let delta = weekday.number - start.weekday
            let day = nth == -1 ? edge - (7 - delta) % 7 : 1 + (7 + delta) % 7 + 7 * (nth - 1)
            date = HolidayDate(year: year, month: month, day: day)
        }
        return date.map { [$0] } ?? []
    }
}

extension Shift {
    func apply(to date: HolidayDate) -> HolidayDate? {
        for item in cases where item.on.contains(where: { $0.number == date.weekday }) {
            return date.relative(to: item.weekday, forward: item.direction == .next)
        }
        return substituteOnly == true ? nil : date
    }
}
