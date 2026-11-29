import Foundation

/// Parses the CLI's `--due` text. Forms (case-insensitive), each with an optional time:
/// `today`, `tomorrow`, `+3d`, `+2w`, a weekday (`mon` … `sunday`, the next one after today),
/// `2026-12-01`; and a time alone (`14:30`, today). A time is `HH:mm` after a space or `T`.
public enum DueDate {
    public struct Value: Equatable, Sendable {
        public var date: Date
        public var hasTime: Bool
    }

    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> Value? {
        var text = text.lowercased()
        if let separator = text.range(of: #"(?<=\d)t(?=\d)"#, options: .regularExpression) {
            text.replaceSubrange(separator, with: " ")
        }
        var words = text.split(separator: " ").map(String.init)
        guard !words.isEmpty, words.count <= 2 else { return nil }

        var time: (hour: Int, minute: Int)?
        if let last = words.last, let parsed = parseTime(last) {
            time = parsed
            words.removeLast()
        }
        let today = calendar.startOfDay(for: now)
        let day: Date?
        switch words.first {
        case nil: day = time == nil ? nil : today
        case "today": day = today
        case "tomorrow": day = calendar.date(byAdding: .day, value: 1, to: today)
        case let word? where word.hasPrefix("+"): day = offset(String(word.dropFirst()), from: today, calendar)
        case let word?: day = weekday(word, after: today, calendar) ?? isoDay(word, calendar)
        }
        guard words.count <= 1, let day else { return nil }
        guard let time else { return Value(date: day, hasTime: false) }
        guard let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day) else {
            return nil
        }
        return Value(date: date, hasTime: true)
    }

    private static func parseTime(_ word: String) -> (hour: Int, minute: Int)? {
        let parts = word.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute), parts[1].count == 2 else { return nil }
        return (hour, minute)
    }

    private static func offset(_ text: String, from day: Date, _ calendar: Calendar) -> Date? {
        guard let unit = text.last, let count = Int(text.dropLast()), count >= 0 else { return nil }
        switch unit {
        case "d": return calendar.date(byAdding: .day, value: count, to: day)
        case "w": return calendar.date(byAdding: .day, value: 7 * count, to: day)
        default: return nil
        }
    }

    private static func weekday(_ word: String, after day: Date, _ calendar: Calendar) -> Date? {
        let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        guard word.count >= 3, let index = names.firstIndex(where: { word.hasPrefix($0) }) else { return nil }
        let full = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"][index]
        guard full.hasPrefix(word) || word == names[index] else { return nil }
        let current = calendar.component(.weekday, from: day) - 1
        var ahead = (index - current + 7) % 7
        if ahead == 0 { ahead = 7 }
        return calendar.date(byAdding: .day, value: ahead, to: day)
    }

    private static func isoDay(_ word: String, _ calendar: Calendar) -> Date? {
        let parts = word.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        guard let date = calendar.date(from: components),
              calendar.component(.day, from: date) == parts[2] else { return nil }
        return date
    }
}
