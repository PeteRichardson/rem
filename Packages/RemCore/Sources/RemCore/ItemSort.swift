import Foundation

/// The order of the rows in the Mac app's outline. The user sets it in View ▸ Sort By, and
/// it is in the App Group defaults. It is not synced: each Mac can have a different order.
///
/// In each order, open items are above completed items.
public enum ItemSort: String, CaseIterable, Sendable {
    /// Quadrant order (DO, PLAN, DELEGATE, ELIMINATE), then rank, then manual order.
    case priority
    /// Creation date, oldest first.
    case oldestFirst
    /// Creation date, newest first.
    case newestFirst

    public static let key = "itemSort"
    public static let fallback = ItemSort.priority

    public static func resolve(defaults: UserDefaults? = UserDefaults(suiteName: StoreLocation.defaultAppGroup))
        -> ItemSort {
        defaults?.string(forKey: key).flatMap(ItemSort.init(rawValue:)) ?? fallback
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.key)
    }

    /// The menu name, and the text after "Sort:" in the toolbar.
    public var title: String {
        switch self {
        case .priority: "Priority"
        case .oldestFirst: "Oldest First"
        case .newestFirst: "Newest First"
        }
    }

    /// The order after this one, for the key that cycles through the orders.
    public var next: ItemSort {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// True when this order puts the two items at the same place, so that the manual order
    /// decides which is first. Move Up and Move Down pass a row only when it ties: other moves
    /// would not show. In an age order, two items almost never tie.
    public func ties(_ a: Item, _ b: Item) -> Bool {
        isBefore(a, b) == nil
    }

    /// The items in this order. Manual order breaks a tie.
    public func sorted(_ items: [Item]) -> [Item] {
        items.sortedManually().enumerated().sorted { lhs, rhs in
            isBefore(lhs.element, rhs.element) ?? (lhs.offset < rhs.offset)
        }.map(\.element)
    }

    /// True when `a` comes before `b`, false when after, nil for a tie.
    private func isBefore(_ a: Item, _ b: Item) -> Bool? {
        if a.isCompleted != b.isCompleted { return !a.isCompleted }
        switch self {
        case .priority:
            if a.quadrant != b.quadrant { return a.quadrant < b.quadrant }
            if a.rank != b.rank { return a.rank < b.rank }
        case .oldestFirst:
            if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        case .newestFirst:
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
        }
        return nil
    }
}
