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
    /// would not show. In an age order, two items almost never tie. Sub-items always tie:
    /// they show in manual order in every sort.
    public func ties(_ a: Item, _ b: Item) -> Bool {
        a.parent != nil || isBefore(a, b) == nil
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

/// One section of a list of top-level rows: the open rows of one quadrant, all the open rows,
/// or the completed rows.
public struct ItemSection: Identifiable {
    public enum Kind: Hashable, Sendable {
        /// The open rows of one quadrant, in the Priority order.
        case quadrant(Quadrant)
        /// All the open rows, in an age order.
        case all
        /// The completed rows, below the other sections.
        case completed
    }

    public let kind: Kind
    public let items: [Item]

    public init(kind: Kind, items: [Item]) {
        self.kind = kind
        self.items = items
    }

    /// The quadrant of every row in a `.quadrant` section, else `nil`. Only a quadrant section
    /// takes a drop.
    public var quadrant: Quadrant? {
        if case .quadrant(let quadrant) = kind { quadrant } else { nil }
    }

    public var id: Kind { kind }
}

public extension ItemSort {
    /// The rows in this order, in sections. Priority makes one section of open rows for each
    /// of `quadrants`, in grid order, also when it has no rows, so that the user can drop
    /// items on it. An age order makes one section with all the open rows, when there are
    /// some. The completed rows are in a last section, when there are some.
    func sections(_ items: [Item], quadrants: [Quadrant] = Quadrant.allCases) -> [ItemSection] {
        let sorted = sorted(items)
        let open = sorted.filter { !$0.isCompleted }
        var sections: [ItemSection]
        if self == .priority {
            sections = quadrants.sorted().map { quadrant in
                ItemSection(kind: .quadrant(quadrant), items: open.filter { $0.quadrant == quadrant })
            }
        } else {
            sections = open.isEmpty ? [] : [ItemSection(kind: .all, items: open)]
        }
        let completed = sorted.filter(\.isCompleted)
        if !completed.isEmpty { sections.append(ItemSection(kind: .completed, items: completed)) }
        return sections
    }
}
