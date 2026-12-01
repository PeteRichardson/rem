import Foundation

/// A view of the items: the sidebar rows of the apps.
///
/// Each filter gives its top-level rows (`roots`) and the sub-items shown under a row
/// (`children`). An item whose ancestor also matches shows under that ancestor, not again
/// as a top-level row.
public enum ItemFilter: Hashable, Sendable {
    /// Visible top-level items, with their sub-items.
    case all
    /// Open items due today or before.
    case today
    /// Completed items, newest first, with no sub-items.
    case done
    /// Visible top-level items in one quadrant, in grid order.
    case quadrant(Quadrant)
    /// Visible items with this tag (a normalized name).
    case tag(String)

    /// The sidebar name. A quadrant shows the user's title from `names`.
    public func title(_ names: QuadrantNames) -> String {
        switch self {
        case .all: "All"
        case .today: "Today"
        case .done: "Done"
        case .quadrant(let quadrant): names.title(quadrant)
        case .tag(let name): "#\(name)"
        }
    }

    /// False for Done: it always shows the newest completed items first.
    public var usesSort: Bool { self != .done }

    /// The top-level rows. With a `sort`, each view but Done uses that order; without one,
    /// each view has its own order (as the widgets and the CLI show it).
    public func roots(_ items: [Item], sort: ItemSort? = nil, now: Date = Date(),
                      calendar: Calendar = .current) -> [Item] {
        let roots = ownOrderRoots(items, now: now, calendar: calendar)
        guard let sort, usesSort else { return roots }
        return sort.sorted(roots)
    }

    /// The top-level rows in the view's own order: due date for Today, completion date for
    /// Done, grid order for a quadrant, else manual order.
    private func ownOrderRoots(_ items: [Item], now: Date, calendar: Calendar) -> [Item] {
        let visible = items.filter { $0.isVisible(on: now, calendar: calendar) }
        switch self {
        case .all:
            return visible.filter { $0.parent == nil }.sortedManually()
        case .today:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
            let due = visible.filter { item in
                !item.isCompleted && (item.dueDate.map { $0 < tomorrow } ?? false)
            }
            return Self.forest(due).sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        case .done:
            return items.filter(\.isCompleted)
                .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        case .quadrant(let quadrant):
            return visible.filter { $0.parent == nil && $0.quadrant == quadrant }.sortedForQuadrant()
        case .tag(let name):
            return Self.forest(visible.filter { $0.tagNames.contains(name) }).sortedManually()
        }
    }

    /// The top-level rows in sections (see `ItemSort.sections`). A quadrant view has only the
    /// section of its quadrant. Done has its own order, in one section of completed rows.
    public func sections(_ items: [Item], sort: ItemSort, now: Date = Date(),
                         calendar: Calendar = .current) -> [ItemSection] {
        // `ItemSort.sections` sorts the rows, so they are not sorted here.
        let roots = roots(items, now: now, calendar: calendar)
        guard usesSort else { return roots.isEmpty ? [] : [ItemSection(kind: .completed, items: roots)] }
        if case .quadrant(let quadrant) = self { return sort.sections(roots, quadrants: [quadrant]) }
        return sort.sections(roots)
    }

    /// The sub-items shown under a row, in manual order in every sort: sub-items are done in
    /// order, so a completed sub-item keeps its place.
    public func children(of item: Item, now: Date = Date(), calendar: Calendar = .current) -> [Item] {
        if self == .done { return [] }
        return item.sortedChildren.filter { $0.isVisible(on: now, calendar: calendar) }
    }

    /// Values for an item made while this filter is shown, so that the new item shows in it.
    public func newItem(title: String, now: Date = Date(), calendar: Calendar = .current) -> NewItem {
        switch self {
        case .all, .done: NewItem(title: title)
        case .today: NewItem(title: title, dueDate: calendar.startOfDay(for: now))
        case .quadrant(let quadrant): NewItem(title: title, quadrant: quadrant)
        case .tag(let name): NewItem(title: title, tags: [name])
        }
    }

    /// `matches` without the items that have a matching ancestor.
    static func forest(_ matches: [Item]) -> [Item] {
        let set = Set(matches.map(\.persistentModelID))
        return matches.filter { item in
            var node = item.parent
            while let current = node {
                if set.contains(current.persistentModelID) { return false }
                node = current.parent
            }
            return true
        }
    }
}

public extension Item {
    /// An open item past its due date. An all-day item is overdue from the next day.
    func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard !isCompleted, let dueDate else { return false }
        return dueHasTime ? dueDate < now : calendar.startOfDay(for: now) > dueDate
    }
}

public extension NewItem {
    /// Quick-entry text: "ui Call the bank #home". A first word that is a `t` priority or a
    /// title that the user set (`names`), with an optional + or -, sets the priority when
    /// more words follow (`QuadrantNames.priority(argument:)`). The built-in names (do, PLAN, ...) stay in the title, so that
    /// "Plan the trip" keeps its first word. Each word that starts with # is a tag.
    init(quickEntry text: String, names: QuadrantNames) {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var priority: TPriority?
        if words.count > 1, let first = names.priority(argument: words[0], builtInNames: false) {
            priority = first
            words.removeFirst()
        }
        let split = TitleParser.split(words.joined(separator: " "))
        self.init(title: split.title, quadrant: priority?.quadrant, rank: priority?.rank, tags: split.tags)
    }
}
