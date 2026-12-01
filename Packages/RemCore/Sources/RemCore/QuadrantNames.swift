import Foundation

/// One of the three texts that each quadrant shows.
public enum QuadrantText: String, CaseIterable, Sendable {
    /// "DO": the sidebar, the outline and the CLI argument.
    case title
    /// "URGENT/IMPORTANT": the console grid boxes and the printed sections.
    case heading
    /// "Do it at once, and do it yourself.": the outline header.
    case action
}

/// The texts that the user shows for the quadrants. Each text that the user did not set is
/// the default (`Quadrant.defaultTitle`, ...). Every client gets these from
/// `ItemRepository.quadrantNames()`, so that a change shows on all devices and in the CLI.
public struct QuadrantNames: Equatable, Sendable {
    private var custom: [Quadrant: [QuadrantText: String]] = [:]

    public init() {}

    /// The words that can start a `rem` command line: the subcommands, `help` and the `t`
    /// short commands. A title is not allowed to be one of them, because `rem <title> <words>`
    /// adds an item. The CLI tests check that this list matches the CLI.
    public static let commandNames: Set<String> = [
        "grid", "list", "add", "edit", "move", "pri", "tag", "tags", "done", "undone", "delete",
        "print", "import", "config", "install", "help", "c", "d", "m", "h",
    ]

    /// The user's text, or `nil` for the default. Setting `nil` resets to the default.
    public subscript(quadrant: Quadrant, text: QuadrantText) -> String? {
        get { custom[quadrant]?[text] }
        set { custom[quadrant, default: [:]][text] = newValue }
    }

    /// Sets the user's text, trimmed. Throws for an empty text, and for a title that
    /// another quadrant uses (its raw value, its title or its default title): the CLI
    /// argument parser must find exactly one quadrant for each name.
    public mutating func set(_ value: String, _ quadrant: Quadrant, _ text: QuadrantText) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw RemError.invalidArgument("The \(text.rawValue) of a quadrant must not be empty. To use the default, reset it.")
        }
        if text == .title {
            let lower = trimmed.lowercased()
            if TPriority(name: lower) != nil {
                throw RemError.invalidArgument("'\(trimmed)' is a t priority. A quadrant title must not be one.")
            }
            if Self.commandNames.contains(lower) {
                throw RemError.invalidArgument("'\(trimmed)' is a rem command. A quadrant title must not be one.")
            }
            // A name with a sign is also a priority ("Urgent+", #31), so a title must not be
            // another quadrant's name with a sign, nor that name without its sign.
            for other in Quadrant.allCases where other != quadrant {
                let names = [other.rawValue, title(other).lowercased(), other.defaultTitle.lowercased()]
                if names.contains(where: { Self.isName(lower, orSigned: $0) || Self.isName($0, orSigned: lower) }) {
                    throw RemError.invalidArgument("The \(title(other)) quadrant (\(other.rawValue)) uses the name '\(trimmed)'.")
                }
            }
        }
        self[quadrant, text] = trimmed
    }

    public func isCustom(_ quadrant: Quadrant, _ text: QuadrantText) -> Bool {
        self[quadrant, text] != nil
    }

    /// The text to show: the user's text, else the default.
    public func text(_ quadrant: Quadrant, _ text: QuadrantText) -> String {
        self[quadrant, text] ?? quadrant.defaultText(text)
    }

    public func title(_ quadrant: Quadrant) -> String { text(quadrant, .title) }
    public func heading(_ quadrant: Quadrant) -> String { text(quadrant, .heading) }
    public func action(_ quadrant: Quadrant) -> String { text(quadrant, .action) }

    /// Accepts the raw value ("do"), the user's title, or the default title, case-insensitive.
    /// The default title stays valid after a change, so that scripts do not break.
    public func quadrant(argument: String) -> Quadrant? {
        // In this order: titles that collide can still come from two devices at one time.
        let lower = argument.lowercased()
        return Quadrant.allCases.first { $0.rawValue == lower }
            ?? Quadrant.allCases.first { title($0).lowercased() == lower }
            ?? Quadrant.allCases.first { $0.defaultTitle.lowercased() == lower }
    }

    /// A priority argument, case-insensitive: a `t` name or digit ("uih", "2"); else a
    /// quadrant name, which sets the normal rank, as "ui" does. A `+` or `-` after the name
    /// sets the high or low rank ("Urgent+"); ELIMINATE ignores it, as `t` does. An exact
    /// name wins over a sign, so that a title such as "C++" is possible. The CLI accepts every
    /// quadrant argument (`quadrant(argument:)`). Quick entry sets `builtInNames` to false and
    /// accepts only the titles that the user set, so that "Plan the trip" keeps its first word.
    public func priority(argument: String, builtInNames: Bool = true) -> TPriority? {
        if let level = TPriority(name: argument) { return level }
        if let quadrant = quadrant(name: argument, builtInNames: builtInNames) {
            return TPriority(quadrant: quadrant, rank: .normal)
        }
        guard let last = argument.last, let rank = Rank(sign: last),
              let quadrant = quadrant(name: String(argument.dropLast()), builtInNames: builtInNames)
        else { return nil }
        return TPriority(quadrant: quadrant, rank: rank)
    }

    /// Every quadrant argument, or only the titles that the user set.
    private func quadrant(name: String, builtInNames: Bool) -> Quadrant? {
        if builtInNames { return quadrant(argument: name) }
        let lower = name.lowercased()
        return Quadrant.allCases.first { self[$0, .title]?.lowercased() == lower }
    }

    /// True when `text` is `name`, or `name` with a rank sign after it ("urgent+").
    private static func isName(_ text: String, orSigned name: String) -> Bool {
        text == name || (text.dropLast() == name && text.last.flatMap(Rank.init(sign:)) != nil)
    }
}

public extension Quadrant {
    func defaultText(_ text: QuadrantText) -> String {
        switch text {
        case .title: defaultTitle
        case .heading: defaultHeading
        case .action: defaultAction
        }
    }
}
