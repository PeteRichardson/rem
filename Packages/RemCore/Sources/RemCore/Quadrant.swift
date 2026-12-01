/// One cell of the Eisenhower matrix, in the standard (and `t`) layout:
///
///     DO (urgent, important)        | PLAN (important, not urgent)
///     ------------------------------+-------------------------------
///     DELEGATE (urgent, unimportant)| ELIMINATE (neither)
public enum Quadrant: String, CaseIterable, Codable, Sendable, Comparable {
    case doFirst = "do"
    case plan
    case delegate
    case eliminate

    /// Grid order: DO, PLAN, DELEGATE, ELIMINATE.
    public static func < (lhs: Quadrant, rhs: Quadrant) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }

    public init(urgent: Bool, important: Bool) {
        switch (urgent, important) {
        case (true, true): self = .doFirst
        case (false, true): self = .plan
        case (true, false): self = .delegate
        case (false, false): self = .eliminate
        }
    }

    public var isUrgent: Bool { self == .doFirst || self == .delegate }
    public var isImportant: Bool { self == .doFirst || self == .plan }

    /// The action title shown on the grid, when the user did not set one (`QuadrantNames`).
    public var defaultTitle: String {
        switch self {
        case .doFirst: "DO"
        case .plan: "PLAN"
        case .delegate: "DELEGATE"
        case .eliminate: "ELIMINATE"
        }
    }

    /// The box heading shown on the console grid, when the user did not set one.
    public var defaultHeading: String {
        switch self {
        case .doFirst: "URGENT/IMPORTANT"
        case .plan: "NOT URGENT/IMPORTANT"
        case .delegate: "URGENT/NOT IMPORTANT"
        case .eliminate: "NOT URGENT/NOT IMPORTANT"
        }
    }

    /// What the Eisenhower method says to do with items in this quadrant, when the user did
    /// not set a text.
    public var defaultAction: String {
        switch self {
        case .doFirst: "Do it at once, and do it yourself."
        case .plan: "Give it an end date, and do it yourself."
        case .delegate: "Delegate it."
        case .eliminate: "Drop it."
        }
    }
}

/// Order inside a quadrant. Matches `t`'s high / normal / low suffixes.
public enum Rank: Int, CaseIterable, Codable, Sendable, Comparable {
    case high = 0
    case normal = 1
    case low = 2

    public static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }

    /// "high", "normal" or "low", as the CLI shows it.
    public var title: String { "\(self)" }

    /// "H", "N" or "L", for a small button.
    public var letter: String { title.prefix(1).uppercased() }

    /// The sign after a quadrant name in a priority argument ("Urgent+"): + is high, - is low.
    public init?(sign: Character) {
        switch sign {
        case "+": self = .high
        case "-": self = .low
        default: return nil
        }
    }

    /// The next rank up or down, or nil when there is none.
    public func stepped(up: Bool) -> Rank? { Rank(rawValue: rawValue + (up ? -1 : 1)) }
}

/// `t`'s ten priority levels (ported from `t/Sources/t/Priority.swift`).
///
/// `t` keeps the quadrant in the Reminders priority field. rem keeps `urgent`, `important`
/// and `rank` instead, and uses this type to parse `t`'s names and digits on the command
/// line and to map Reminders priorities during `rem import`.
public enum TPriority: Int, CaseIterable, Sendable {
    case uih = 1, ui = 2, uil = 3
    case nuih = 4, nui = 5, nuil = 6
    case unih = 7, uni = 8, unil = 9
    case nuni = 0

    public var quadrant: Quadrant {
        switch self {
        case .uih, .ui, .uil: .doFirst
        case .nuih, .nui, .nuil: .plan
        case .unih, .uni, .unil: .delegate
        case .nuni: .eliminate
        }
    }

    public var rank: Rank {
        switch self {
        case .uih, .nuih, .unih: .high
        case .uil, .nuil, .unil: .low
        case .ui, .nui, .uni, .nuni: .normal
        }
    }

    public var name: String { "\(self)" }

    /// The inverse mapping. ELIMINATE has one level only, so its rank is ignored.
    public init(quadrant: Quadrant, rank: Rank) {
        switch quadrant {
        case .doFirst: self = [.uih, .ui, .uil][rank.rawValue]
        case .plan: self = [.nuih, .nui, .nuil][rank.rawValue]
        case .delegate: self = [.unih, .uni, .unil][rank.rawValue]
        case .eliminate: self = .nuni
        }
    }

    /// Accepts the case name ("ui", "nuih", ...) or the digit ("2", "4", ...), as `t` does.
    public init?(name: String) {
        let lower = name.lowercased()
        if let match = TPriority.allCases.first(where: { "\($0)" == lower }) {
            self = match
        } else if let digit = Int(lower), let match = TPriority(rawValue: digit) {
            self = match
        } else {
            return nil
        }
    }

    /// Maps any Reminders priority to a `t` level. Values outside 0–9 map to `nuni`.
    public init(remindersPriority: Int) {
        self = TPriority(rawValue: remindersPriority) ?? .nuni
    }
}
