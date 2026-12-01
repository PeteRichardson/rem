import ArgumentParser
import Darwin
import Foundation
import RemCore
import SwiftData

/// An error that is not a usage error: ArgumentParser prints "Error: <message>", with no usage text.
struct CLIError: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

/// The store and the repository for one CLI run.
struct Session {
    let container: ModelContainer
    let repo: ItemRepository
    let ids: [UUID: String]
    /// The user's quadrant names, from the store.
    let names: QuadrantNames

    /// The store, opened once for each run: the `t` short form reads the names before the
    /// command opens its session.
    private static let store = Result { try RemStore.makeContainer(.forCLI()) }

    static func open() throws -> Session {
        let container: ModelContainer
        do {
            container = try store.get()
        } catch {
            throw CLIError("Cannot open the store: \(error.localizedDescription)")
        }
        let repo = ItemRepository(container: container)
        try repo.mergeDuplicates()
        return Session(container: container, repo: repo, ids: try repo.shortIDs(), names: try repo.quadrantNames())
    }

    /// The user's quadrant names, or the defaults when the store cannot open (the command
    /// then reports the error). For the `t` short form: it reads the store and changes nothing.
    static func quadrantNames() -> QuadrantNames {
        guard let container = try? store.get() else { return QuadrantNames() }
        return (try? ItemRepository(container: container).quadrantNames()) ?? QuadrantNames()
    }

    /// A new session on the same store, with short IDs for the changed data. Item changes
    /// do not change the quadrant names, so they stay.
    func refreshed() throws -> Session {
        Session(container: container, repo: repo, ids: try repo.shortIDs(), names: names)
    }

    func id(_ item: Item) -> String { ids[item.uuid] ?? item.hexID }

    /// A quadrant argument: the raw value, the user's title or the default title.
    func quadrant(_ text: String) throws -> Quadrant {
        guard let quadrant = names.quadrant(argument: text) else {
            let choices = Quadrant.allCases.map { "\($0.rawValue) (\(names.title($0)))" }.joined(separator: ", ")
            throw ValidationError("'\(text)' is not a quadrant. Use \(choices).")
        }
        return quadrant
    }

    func resolve(_ ids: [String]) throws -> [Item] {
        do {
            return try ids.map(repo.resolve)
        } catch let error as RemError {
            throw CLIError(error.localizedDescription)
        }
    }
}

/// Runs `body` and changes `RemError` into a clean CLI error.
func remCall<T>(_ body: () throws -> T) throws -> T {
    do {
        return try body()
    } catch let error as RemError {
        throw CLIError(error.localizedDescription)
    }
}

/// A priority argument: a `t` name or digit, or a quadrant name with an optional + or - (`QuadrantNames.priority(argument:)`).
func parsePriority(_ text: String, names: QuadrantNames) throws -> TPriority {
    guard let priority = names.priority(argument: text) else {
        let titles = Quadrant.allCases.map { names.title($0) }.joined(separator: ", ")
        throw ValidationError("'\(text)' is not a priority. Use a quadrant name (\(titles)), with + or - for the high or low rank (\(names.title(.doFirst))+), or uih, ui, uil, nuih, nui, nuil, unih, uni, unil, nuni or 0-9.")
    }
    return priority
}

func parseDue(_ text: String) throws -> DueDate.Value {
    guard let value = DueDate.parse(text) else {
        throw ValidationError("'\(text)' is not a date. Use today, tomorrow, +3d, +2w, fri, 2026-12-01, with an optional HH:mm.")
    }
    return value
}

enum Terminal {
    static var isInteractive: Bool { isatty(STDOUT_FILENO) != 0 }

    static var columns: Int {
        var size = winsize()
        if ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0, size.ws_col > 0 { return Int(size.ws_col) }
        if let value = ProcessInfo.processInfo.environment["COLUMNS"].flatMap(Int.init) { return value }
        return 80
    }

    /// Color when stdout is a terminal and `NO_COLOR` is not set.
    static var useColor: Bool {
        isInteractive && ProcessInfo.processInfo.environment["NO_COLOR"] == nil
    }

    /// Asks a yes/no question on stdin. No terminal = no.
    static func confirm(_ question: String) -> Bool {
        guard isatty(STDIN_FILENO) != 0 else { return false }
        Swift.print("\(question) [y/N] ", terminator: "")
        fflush(stdout)
        guard let answer = readLine()?.lowercased() else { return false }
        return answer == "y" || answer == "yes"
    }
}

enum Format {
    static func due(_ item: Item) -> String? {
        guard let date = item.dueDate else { return nil }
        let day = isoDay(date)
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        return item.dueHasTime ? day + String(format: " %02d:%02d", time.hour ?? 0, time.minute ?? 0) : day
    }

    static func isoDay(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// `[ ] 9d2 1 Title  #home  due 2026-12-01`
    static func line(_ item: Item, id: String, color: Bool) -> String {
        let check = item.isCompleted ? "[x]" : "[ ]"
        var parts = ["\(check) \(paint(id, 210, color)) \(item.tPriority.rawValue) "
                     + paint(item.title, item.isCompleted ? 238 : 255, color)]
        let tags = item.tagNames.map { "#\($0)" }.joined(separator: " ")
        if !tags.isEmpty { parts.append(paint(tags, 117, color)) }
        if let due = due(item) { parts.append(paint("due \(due)", isOverdue(item) ? 203 : 180, color)) }
        return parts.joined(separator: "  ")
    }

    static func isOverdue(_ item: Item, now: Date = Date()) -> Bool { item.isOverdue(now: now) }

    static func paint(_ text: String, _ code: Int, _ color: Bool) -> String {
        color ? "\u{1B}[38;5;\(code)m\(text)\u{1B}[m" : text
    }
}

/// `--show-grid`: added by the `t` short forms, so the grid follows a change (as in `t`).
struct GridAfter: ParsableArguments {
    @Flag(name: .customLong("show-grid"), help: .hidden)
    var showGrid = false

    func showIfAsked(_ session: Session) throws {
        guard showGrid else { return }
        try Grid.render(try session.refreshed())
    }
}
