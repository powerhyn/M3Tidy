import Foundation

/// 기록일. 시각 정보 없이 연·월·일만 가진다.
public struct JournalDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// `YYYY-MM-DD` 형식만 받는다. 존재하지 않는 날짜(2월 30일 등)는 nil.
    public init?(string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2])
        else { return nil }
        let candidate = JournalDate(y, m, d)
        guard let roundTrip = candidate.asDate.map(JournalDate.init(utcDate:)), roundTrip == candidate else { return nil }
        self = candidate
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public func adding(days: Int) -> JournalDate {
        guard let base = asDate,
              let moved = Self.utc.date(byAdding: .day, value: days, to: base)
        else { return self }
        return JournalDate(utcDate: moved)
    }

    public static func < (lhs: JournalDate, rhs: JournalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    // MARK: - 내부 계산용 (UTC 자정)

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private var asDate: Date? {
        Self.utc.date(from: DateComponents(year: year, month: month, day: day))
    }

    private init(utcDate: Date) {
        let c = Self.utc.dateComponents([.year, .month, .day], from: utcDate)
        self.init(c.year!, c.month!, c.day!)
    }
}

/// 하루의 시작 시각(기본 06:00)을 기준으로 실제 시각을 기록일로 바꾼다.
public struct JournalClock: Sendable {
    public var startHour: Int
    public var calendar: Calendar

    public init(startHour: Int = 6, calendar: Calendar = .current) {
        self.startHour = startHour
        self.calendar = calendar
    }

    public func journalDate(for date: Date) -> JournalDate {
        let c = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        let calendarDay = JournalDate(c.year!, c.month!, c.day!)
        return (c.hour ?? 0) < startHour ? calendarDay.adding(days: -1) : calendarDay
    }

    /// `date` 이후 처음 오는 하루 시작 시각.
    public func nextBoundary(after date: Date) -> Date {
        let next = journalDate(for: date).adding(days: 1)
        return calendar.date(from: DateComponents(year: next.year, month: next.month, day: next.day, hour: startHour))!
    }
}
