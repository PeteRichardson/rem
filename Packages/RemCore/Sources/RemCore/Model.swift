import Foundation
import SwiftData

// CloudKit rules for this schema: every attribute is optional or has a default, every
// relationship is optional and has an inverse, and nothing is `@Attribute(.unique)`.
// Duplicates that CloudKit can make are merged by `ItemRepository.mergeDuplicates()`.

/// One to-do item. Items nest to any depth through `parent` / `children`.
@Model
public final class Item {
    /// Stable ID across devices. The CLI's short IDs come from it.
    public var uuid: UUID = UUID()
    public var title: String = ""
    public var notes: String = ""
    public var isCompleted: Bool = false
    public var completedAt: Date?
    public var dueDate: Date?
    /// `false` = an all-day due date; the alert then uses the all-day alert time.
    public var dueHasTime: Bool = false
    public var urgent: Bool = false
    public var important: Bool = false
    /// `Rank.rawValue`: order inside the quadrant.
    public var rankValue: Int = Rank.normal.rawValue
    /// Manual order among siblings. Fractional, so a move changes one row only.
    public var sortIndex: Double = 0
    public var parent: Item?
    @Relationship(deleteRule: .cascade, inverse: \Item.parent)
    public var children: [Item]? = []
    public var tags: [Tag]? = []
    public var createdAt: Date = Date()
    public var modifiedAt: Date = Date()
    /// EventKit `calendarItemExternalIdentifier` of the reminder this item was imported from.
    public var importedFrom: String?

    public init(title: String, uuid: UUID = UUID(), createdAt: Date = Date()) {
        self.uuid = uuid
        self.title = title
        self.createdAt = createdAt
        self.modifiedAt = createdAt
    }

    public var rank: Rank {
        get { Rank(rawValue: rankValue) ?? .normal }
        set { rankValue = newValue.rawValue }
    }

    public var quadrant: Quadrant {
        get { Quadrant(urgent: urgent, important: important) }
        set {
            urgent = newValue.isUrgent
            important = newValue.isImportant
        }
    }

    /// The `t` level for this item's quadrant and rank.
    public var tPriority: TPriority { TPriority(quadrant: quadrant, rank: rank) }

    /// Children in manual order.
    public var sortedChildren: [Item] { (children ?? []).sortedManually() }

    /// Tag names, sorted.
    public var tagNames: [String] { (tags ?? []).map(\.name).sorted() }

    /// The item's ID as 32 lower-case hex characters, with no dashes.
    public var hexID: String { uuid.hexString }

    /// The parent, the parent's parent, ... up to the top item.
    public var ancestors: [Item] {
        var result: [Item] = []
        var node = parent
        while let current = node {
            result.append(current)
            node = current.parent
        }
        return result
    }

    /// `true` for ancestors of this item (its parent, the parent's parent, ...).
    public func hasAncestor(_ other: Item) -> Bool {
        ancestors.contains { $0 === other }
    }

    /// Open items, and items completed today, stay in the normal views (as in `t`).
    public func isVisible(on day: Date, calendar: Calendar = .current) -> Bool {
        guard isCompleted else { return true }
        guard let completedAt else { return false }
        return calendar.isDate(completedAt, inSameDayAs: day)
    }

    func touch(_ now: Date = Date()) { modifiedAt = now }
}

/// A tag. Names are lower-case and have no `#`.
@Model
public final class Tag {
    public var name: String = ""
    public var createdAt: Date = Date()
    @Relationship(deleteRule: .nullify, inverse: \Item.tags)
    public var items: [Item]? = []

    public init(name: String, createdAt: Date = Date()) {
        self.name = Tag.normalize(name)
        self.createdAt = createdAt
    }

    /// "#Home Stuff " -> "home-stuff". Returns "" for an empty name.
    public static func normalize(_ name: String) -> String {
        var trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasPrefix("#") { trimmed.removeFirst() }
        return trimmed.split(whereSeparator: \.isWhitespace).joined(separator: "-").lowercased()
    }
}

/// The user's texts for one quadrant (see `QuadrantNames`). A `nil` text is the default.
/// This is in the store, not in the App Group defaults, so that CloudKit syncs it to every
/// device and the CLI reads it. There is one record for each quadrant that has a custom text;
/// `ItemRepository.mergeDuplicates()` merges the records that two devices make at one time.
@Model
public final class QuadrantLabel {
    /// `Quadrant.rawValue`.
    public var quadrantValue: String = ""
    public var title: String?
    public var heading: String?
    public var action: String?
    public var modifiedAt: Date = Date()

    public init(quadrant: Quadrant, modifiedAt: Date = Date()) {
        quadrantValue = quadrant.rawValue
        self.modifiedAt = modifiedAt
    }

    public var quadrant: Quadrant? { Quadrant(rawValue: quadrantValue) }

    public subscript(text: QuadrantText) -> String? {
        get { self[keyPath: Self.keyPath(text)] }
        set { self[keyPath: Self.keyPath(text)] = newValue }
    }

    private static func keyPath(_ text: QuadrantText) -> ReferenceWritableKeyPath<QuadrantLabel, String?> {
        switch text {
        case .title: \.title
        case .heading: \.heading
        case .action: \.action
        }
    }
}

/// One app setting, as a text value under a key (see `SettingKey`). This is in the store, not
/// in the App Group defaults, so that CloudKit syncs it to every device. There is one record
/// for each key that has a value; `ItemRepository.mergeDuplicates()` merges the records that
/// two devices make at one time.
@Model
public final class Setting {
    /// `SettingKey.rawValue`.
    public var key: String = ""
    public var value: String = ""
    public var modifiedAt: Date = Date()

    public init(key: SettingKey, value: String, modifiedAt: Date = Date()) {
        self.key = key.rawValue
        self.value = value
        self.modifiedAt = modifiedAt
    }
}

public enum SettingKey: String, Sendable {
    /// `InspectorStart.rawValue`.
    case inspectorStart
    /// `"true"` or `"false"`: the inspector state when the user last showed or hid it.
    case inspectorLastShown
}

public extension Array where Element == Item {
    /// Manual order: `sortIndex`, then creation date, then ID (a total order, so output is stable).
    func sortedManually() -> [Item] {
        sorted {
            if $0.sortIndex != $1.sortIndex { return $0.sortIndex < $1.sortIndex }
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.hexID < $1.hexID
        }
    }

    /// Grid order inside one quadrant: open first, then rank, then manual order.
    func sortedForQuadrant() -> [Item] {
        sortedManually().enumerated().sorted { lhs, rhs in
            let l = lhs.element, r = rhs.element
            if l.isCompleted != r.isCompleted { return !l.isCompleted }
            if l.rank != r.rank { return l.rank < r.rank }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }
}

public extension UUID {
    var hexString: String { uuidString.replacingOccurrences(of: "-", with: "").lowercased() }
}

/// The schema, in one place for every process that opens the store.
public enum RemSchema {
    public static let models: [any PersistentModel.Type] = [Item.self, Tag.self, QuadrantLabel.self, Setting.self]
    public static var schema: Schema { Schema(models) }
}
