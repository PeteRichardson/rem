import Foundation
import Testing
@testable import RemCore

struct DueDateTests {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    /// Wednesday 2026-12-02 15:00 UTC.
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 15))! }

    func day(_ d: Int, _ hour: Int? = nil, _ minute: Int = 0, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: d, hour: hour ?? 0, minute: minute))!
    }
    func parse(_ s: String) -> DueDate.Value? { DueDate.parse(s, now: now, calendar: calendar) }

    @Test func keywords() {
        #expect(parse("today") == .init(date: day(2), hasTime: false))
        #expect(parse("Tomorrow") == .init(date: day(3), hasTime: false))
        #expect(parse("tomorrow 09:30") == .init(date: day(3, 9, 30), hasTime: true))
        #expect(parse("17:45") == .init(date: day(2, 17, 45), hasTime: true))
    }

    @Test func offsetsAndWeekdays() {
        #expect(parse("+3d") == .init(date: day(5), hasTime: false))
        #expect(parse("+1w") == .init(date: day(9), hasTime: false))
        #expect(parse("fri") == .init(date: day(4), hasTime: false))
        #expect(parse("wednesday") == .init(date: day(9), hasTime: false))
        #expect(parse("mon 08:00") == .init(date: day(7, 8), hasTime: true))
    }

    @Test func isoDates() {
        #expect(parse("2026-12-25") == .init(date: day(25), hasTime: false))
        #expect(parse("2026-11-30T14:05") == .init(date: day(30, 14, 5, month: 11), hasTime: true))
        #expect(parse("2026-12-25 07:00") == .init(date: day(25, 7), hasTime: true))
    }

    @Test(arguments: ["", "soon", "2026-02-30", "25:00", "+3x", "today tomorrow", "mo", "today 9:5"])
    func rejects(_ text: String) {
        #expect(parse(text) == nil)
    }
}
