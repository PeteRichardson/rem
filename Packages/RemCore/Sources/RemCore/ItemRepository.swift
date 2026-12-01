import Foundation
import SwiftData

public enum RemError: Error, Equatable, LocalizedError {
    case emptyTitle
    case notFound(String)
    case ambiguous(String, matches: [String])
    case cycle
    case openChildren(Int)
    case invalidArgument(String)

    public var errorDescription: String? {
        switch self {
        case .emptyTitle: "An item must have a title."
        case .notFound(let id): "No item has the ID '\(id)'."
        case .ambiguous(let id, let matches):
            "The ID '\(id)' is not unique. It matches: \(matches.joined(separator: ", "))."
        case .cycle: "An item cannot go under itself or under one of its own sub-items."
        case .openChildren(let count):
            "This item has \(count) open sub-item(s). Use --with-children to complete them too."
        case .invalidArgument(let message): message
        }
    }
}

/// The values for a new item.
public struct NewItem: Sendable {
    public var title: String
    public var notes: String = ""
    /// `nil` = the parent's quadrant for a sub-item, else DELEGATE (t priority `uni` with the normal rank).
    public var quadrant: Quadrant?
    /// `nil` = normal, also for a sub-item.
    public var rank: Rank?
    public var tags: [String] = []
    public var dueDate: Date?
    public var dueHasTime: Bool = false

    public init(title: String, notes: String = "", quadrant: Quadrant? = nil, rank: Rank? = nil,
                tags: [String] = [], dueDate: Date? = nil, dueHasTime: Bool = false) {
        self.title = title
        self.notes = notes
        self.quadrant = quadrant
        self.rank = rank
        self.tags = tags
        self.dueDate = dueDate
        self.dueHasTime = dueHasTime
    }
}

/// Where a moved item goes.
public enum MovePosition {
    /// Last child of `parent`; `nil` = last top-level item.
    case under(Item?)
    /// Just before `sibling`, with the same parent as `sibling`.
    case before(Item)
    /// Just after `sibling`, with the same parent as `sibling`.
    case after(Item)
}

/// Every read and change of rem data goes through this type: the apps, the CLI and the
/// App Intents. Each change is saved at once.
public final class ItemRepository {
    public let context: ModelContext
    /// The clock. Tests set a fixed date.
    public var now: () -> Date
    public var calendar: Calendar

    public init(context: ModelContext, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.context = context
        self.now = now
        self.calendar = calendar
    }

    public convenience init(container: ModelContainer) {
        self.init(context: ModelContext(container))
    }

    // MARK: - Reading

    public func allItems() throws -> [Item] {
        try context.fetch(FetchDescriptor<Item>())
    }

    public func allTags() throws -> [Tag] {
        try context.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)]))
    }

    /// Items to show today: open items and items completed today.
    public func visibleItems() throws -> [Item] {
        let today = now()
        return try allItems().filter { $0.isVisible(on: today, calendar: calendar) }
    }

    /// Visible top-level items, in manual order.
    public func roots() throws -> [Item] {
        try visibleItems().filter { $0.parent == nil }.sortedManually()
    }

    /// Visible children of `item`, in manual order.
    public func visibleChildren(of item: Item) -> [Item] {
        let today = now()
        return item.sortedChildren.filter { $0.isVisible(on: today, calendar: calendar) }
    }

    /// The items that `isMatch` selects, as roots of a forest: an item whose ancestor also
    /// matches is shown under that ancestor, not again as a root.
    public func forest(where isMatch: (Item) -> Bool) throws -> [Item] {
        let matches = try visibleItems().filter(isMatch)
        let set = Set(matches.map(\.persistentModelID))
        return matches.filter { item in
            var node = item.parent
            while let current = node {
                if set.contains(current.persistentModelID) { return false }
                node = current.parent
            }
            return true
        }.sortedManually()
    }

    /// Visible top-level items for each quadrant, in grid order.
    public func grid() throws -> [Quadrant: [Item]] {
        let roots = try roots()
        var result: [Quadrant: [Item]] = [:]
        for quadrant in Quadrant.allCases {
            result[quadrant] = roots.filter { $0.quadrant == quadrant }.sortedForQuadrant()
        }
        return result
    }

    /// One group per tag (by name) with the visible items that have the tag, then
    /// "untagged" (`name == nil`): visible top-level items with no tags.
    public func tagGroups() throws -> [(name: String?, items: [Item])] {
        let visible = try visibleItems()
        var groups: [(name: String?, items: [Item])] = []
        for tag in try allTags() {
            let items = visible.filter { item in (item.tags ?? []).contains { $0 === tag } }
            if !items.isEmpty { groups.append((tag.name, items.sortedManually())) }
        }
        let untagged = visible.filter { $0.parent == nil && ($0.tags ?? []).isEmpty }.sortedManually()
        if !untagged.isEmpty { groups.append((nil, untagged)) }
        return groups
    }

    /// Tags with the number of visible open items that have each one.
    public func tagCounts() throws -> [(name: String, openCount: Int)] {
        try allTags().map { tag in
            (tag.name, (tag.items ?? []).filter { !$0.isCompleted }.count)
        }
    }

    // MARK: - Short IDs

    /// The shortest unique prefix of each item's hex ID, never shorter than `minimum`.
    public func shortIDs(minimum: Int = 3) throws -> [UUID: String] {
        let items = try allItems()
        let hexes = items.map(\.hexID).sorted()
        var lengths: [String: Int] = [:]
        for (index, hex) in hexes.enumerated() {
            var needed = minimum
            if index > 0 { needed = max(needed, commonPrefixLength(hex, hexes[index - 1]) + 1) }
            if index + 1 < hexes.count { needed = max(needed, commonPrefixLength(hex, hexes[index + 1]) + 1) }
            lengths[hex] = min(needed, hex.count)
        }
        var result: [UUID: String] = [:]
        for item in items {
            result[item.uuid] = String(item.hexID.prefix(lengths[item.hexID] ?? minimum))
        }
        return result
    }

    /// Finds the one item whose ID starts with `prefix` (dashes and case are ignored).
    public func resolve(_ prefix: String) throws -> Item {
        let key = prefix.lowercased().replacingOccurrences(of: "-", with: "")
        guard !key.isEmpty, key.allSatisfy(\.isHexDigit) else { throw RemError.notFound(prefix) }
        let matches = try allItems().filter { $0.hexID.hasPrefix(key) }
        switch matches.count {
        case 0: throw RemError.notFound(prefix)
        case 1: return matches[0]
        default:
            let ids = try shortIDs()
            throw RemError.ambiguous(prefix, matches: matches.map { ids[$0.uuid] ?? $0.hexID }.sorted())
        }
    }

    /// The item with this `uuid` (for example from a widget row or a `rem://` link).
    public func item(withID id: UUID) throws -> Item {
        var descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.uuid == id })
        descriptor.fetchLimit = 1
        guard let item = try context.fetch(descriptor).first else { throw RemError.notFound(id.hexString) }
        return item
    }

    /// The items with these `uuid`s that exist, in no set order.
    public func items(withIDs ids: Set<UUID>) throws -> [Item] {
        guard !ids.isEmpty else { return [] }
        return try allItems().filter { ids.contains($0.uuid) }
    }

    // MARK: - Changes

    @discardableResult
    public func add(_ new: NewItem, parent: Item? = nil) throws -> Item {
        let title = new.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw RemError.emptyTitle }
        let item = Item(title: title, createdAt: now())
        item.notes = new.notes
        item.quadrant = new.quadrant ?? parent?.quadrant ?? .delegate
        item.rank = new.rank ?? .normal
        item.dueDate = new.dueDate
        item.dueHasTime = new.dueDate != nil && new.dueHasTime
        context.insert(item)
        item.parent = parent
        item.sortIndex = (try siblings(of: parent).filter { $0 !== item }.map(\.sortIndex).max() ?? 0) + 1
        try applyTags(item, add: new.tags, remove: [])
        try context.save()
        return item
    }

    public func move(_ item: Item, to position: MovePosition) throws {
        try place(item, at: position)
        try context.save()
    }

    /// `move` with no save, for a change of several items that saves one time.
    private func place(_ item: Item, at position: MovePosition) throws {
        let newParent: Item?
        switch position {
        case .under(let parent): newParent = parent
        case .before(let sibling), .after(let sibling):
            guard sibling !== item else { return }
            newParent = sibling.parent
        }
        if let newParent, newParent === item || newParent.hasAncestor(item) { throw RemError.cycle }

        var others = try siblings(of: newParent).filter { $0 !== item }.sortedManually()
        if needsRenumber(others) {
            for (index, sibling) in others.enumerated() { sibling.sortIndex = Double(index + 1) }
            others = others.sortedManually()
        }

        let index: Double
        switch position {
        case .under:
            index = (others.last?.sortIndex ?? 0) + 1
        case .before(let sibling):
            let at = others.firstIndex { $0 === sibling } ?? 0
            let previous = at > 0 ? others[at - 1].sortIndex : sibling.sortIndex - 1
            index = (previous + sibling.sortIndex) / 2
        case .after(let sibling):
            let at = others.firstIndex { $0 === sibling } ?? (others.count - 1)
            let next = at + 1 < others.count ? others[at + 1].sortIndex : sibling.sortIndex + 1
            index = (sibling.sortIndex + next) / 2
        }
        item.parent = newParent
        item.sortIndex = index
        item.touch(now())
    }

    public func setPriority(_ items: [Item], quadrant: Quadrant, rank: Rank) throws {
        for item in items {
            item.quadrant = quadrant
            item.rank = rank
            item.touch(now())
        }
        try context.save()
    }

    /// Moves the items to a section of the grid. Each item keeps its rank. A sub-item becomes
    /// the last top-level item, so that it shows in that section; an item under another of
    /// `items` moves with that item and keeps its place.
    public func moveToQuadrant(_ items: [Item], _ quadrant: Quadrant) throws {
        for item in Self.tops(of: items) {
            if item.parent != nil { try place(item, at: .under(nil)) }
            item.quadrant = quadrant
            item.touch(now())
        }
        try context.save()
    }

    /// Changes the rank of the items. Each item keeps its quadrant.
    public func setRank(_ items: [Item], _ rank: Rank) throws {
        for item in items {
            item.rank = rank
            item.touch(now())
        }
        try context.save()
    }

    /// Raises or lowers the rank of each item by one step. An item at the end rank keeps it.
    public func stepRank(_ items: [Item], up: Bool) throws {
        for item in items {
            guard let rank = item.rank.stepped(up: up) else { continue }
            item.rank = rank
            item.touch(now())
        }
        try context.save()
    }

    /// Moves each item one place up or down among the open items at its level, in the order
    /// that the grid and the label show (a top-level item: its quadrant, by rank). A top-level
    /// item that passes an item of another rank takes that rank, so that the move shows.
    /// Selected items next to each other move as one block.
    public func moveInQuadrant(_ items: [Item], up: Bool) throws {
        let selected = Set(items.map(\.persistentModelID))
        // Nearest to the end first, so that each item moves past an item that is not selected.
        let grid = try grid()
        let positions = items.map { item in (item, openLevel(of: item, in: grid).firstIndex { $0 === item } ?? 0) }
        for (item, _) in positions.sorted(by: { up ? $0.1 < $1.1 : $0.1 > $1.1 }) {
            // The order changes after each move, so get it again.
            let level = openLevel(of: item, in: item.parent == nil ? try self.grid() : [:])
            guard let index = level.firstIndex(where: { $0 === item }) else { continue }
            let target = up ? index - 1 : index + 1
            guard level.indices.contains(target), !selected.contains(level[target].persistentModelID) else { continue }
            let neighbor = level[target]
            if item.parent == nil { item.rank = neighbor.rank }
            try place(item, at: up ? .before(neighbor) : .after(neighbor))
        }
        try context.save()
    }

    /// A drop of items between the open rows of one quadrant section, in the Priority order.
    /// `rows` are the open top-level rows of the section, as it shows them, and `offset` is the
    /// place of the drop in `rows`. The items move to `quadrant` and get a rank from the place:
    ///
    /// - the top edge of the section: high,
    /// - the bottom edge: low,
    /// - an empty section: normal,
    /// - the middle of another section: normal,
    /// - the middle of the items' own section: the rank of the row above, so the drop shows.
    ///
    /// A sub-item becomes a top-level item. An item under another of `items` moves with that
    /// item and keeps its place. The manual order puts the items at the drop place, in the
    /// order of `items`. One save, so one undo step.
    public func drop(_ items: [Item], at offset: Int, in quadrant: Quadrant, rows: [Item]) throws {
        let moved = Self.tops(of: items)
        guard !moved.isEmpty else { return }
        let isMoved = { (row: Item) in moved.contains { $0 === row } }
        let others = rows.filter { !isMoved($0) }
        // The drop place in `others`: the rows above the drop that do not move.
        let slot = rows.prefix(max(0, offset)).count { !isMoved($0) }
        let rank: Rank
        if others.isEmpty {
            rank = .normal
        } else if slot == 0 {
            rank = .high
        } else if slot == others.count {
            rank = .low
        } else if moved.allSatisfy({ $0.parent == nil && $0.quadrant == quadrant }) {
            rank = others[slot - 1].rank
        } else {
            rank = .normal
        }

        // The rows sort by rank, then by manual order. Put the items next to a row of their
        // rank that is nearest to the drop place, so that they show there. In
        // `firstOfRank..<afterRank`, every row has that rank.
        let firstOfRank = others.firstIndex { $0.rank >= rank } ?? others.count
        let afterRank = others.firstIndex { $0.rank > rank } ?? others.count
        let at = min(max(slot, firstOfRank), afterRank)
        var position: MovePosition
        if at < afterRank {
            position = .before(others[at])
        } else if at > firstOfRank {
            position = .after(others[at - 1])
        } else {
            position = .under(nil)
        }
        for item in moved {
            item.quadrant = quadrant
            item.rank = rank
            try place(item, at: position)
            position = .after(item)
        }
        try context.save()
    }

    /// A drop of items between the sub-items of `parent`. `level` is the sub-items as the
    /// screen shows them (manual order), and `offset` is the place of the drop in `level`. The
    /// items become sub-items of `parent` at that place, in the order of `items`, and keep
    /// their priority. `parent` and its ancestors do not move. One save, so one undo step.
    public func drop(_ items: [Item], at offset: Int, among level: [Item], of parent: Item) throws {
        let moved = Self.tops(of: items).filter { $0 !== parent && !parent.hasAncestor($0) }
        guard !moved.isEmpty else { return }
        let isMoved = { (row: Item) in moved.contains { $0 === row } }
        // Before the first row at or below the drop that does not move, else after the last
        // row that does not move, else the only sub-items.
        var position: MovePosition
        if let below = level.dropFirst(max(0, offset)).first(where: { !isMoved($0) }) {
            position = .before(below)
        } else if let last = level.last(where: { !isMoved($0) }) {
            position = .after(last)
        } else {
            position = .under(parent)
        }
        for item in moved {
            try place(item, at: position)
            position = .after(item)
        }
        try context.save()
    }

    /// The open items at the level of `item`, in the order that the grid shows.
    private func openLevel(of item: Item, in grid: [Quadrant: [Item]]) -> [Item] {
        let level = if let parent = item.parent { visibleChildren(of: parent) } else { grid[item.quadrant] ?? [] }
        return level.filter { !$0.isCompleted }
    }

    /// `items` without the items that have an ancestor in `items`.
    public static func tops(of items: [Item]) -> [Item] {
        items.filter { item in !items.contains { item !== $0 && item.hasAncestor($0) } }
    }

    public func setPriority(_ items: [Item], to priority: TPriority) throws {
        try setPriority(items, quadrant: priority.quadrant, rank: priority.rank)
    }

    public func updateTags(_ item: Item, add: [String] = [], remove: [String] = []) throws {
        try applyTags(item, add: add, remove: remove)
        item.touch(now())
        try context.save()
    }

    /// Completes `item`. With open sub-items, it throws unless `withChildren` is set.
    public func complete(_ item: Item, withChildren: Bool = false) throws {
        let open = descendants(of: item).filter { !$0.isCompleted }
        if !open.isEmpty && !withChildren { throw RemError.openChildren(open.count) }
        let date = now()
        for node in [item] + open where !node.isCompleted {
            node.isCompleted = true
            node.completedAt = date
            node.touch(date)
        }
        try context.save()
    }

    public func uncomplete(_ item: Item) throws {
        item.isCompleted = false
        item.completedAt = nil
        item.touch(now())
        try context.save()
    }

    /// Deletes `item` and all its sub-items.
    public func delete(_ item: Item) throws {
        context.delete(item)
        try context.save()
    }

    /// Changes title, notes and due date, and adds `addingTags` (the tags the item has stay).
    /// `nil` arguments stay as they are. One save, so one undo step reverts all of it.
    public func edit(_ item: Item, title: String? = nil, addingTags: [String] = [], notes: String? = nil,
                     dueDate: Date?? = nil, dueHasTime: Bool? = nil) throws {
        if let title {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw RemError.emptyTitle }
            item.title = trimmed
        }
        if !addingTags.isEmpty { try applyTags(item, add: addingTags, remove: []) }
        if let notes { item.notes = notes }
        if let dueDate { item.dueDate = dueDate }
        if let dueHasTime { item.dueHasTime = dueHasTime }
        if item.dueDate == nil { item.dueHasTime = false }
        item.touch(now())
        try context.save()
    }

    /// The tag with this name; makes it when necessary.
    public func tag(named name: String) throws -> Tag {
        let normalized = Tag.normalize(name)
        guard !normalized.isEmpty else { throw RemError.invalidArgument("A tag must have a name.") }
        var descriptor = FetchDescriptor<Tag>(predicate: #Predicate { $0.name == normalized },
                                              sortBy: [SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first { return existing }
        let tag = Tag(name: normalized, createdAt: now())
        context.insert(tag)
        return tag
    }

    // MARK: - Quadrant names

    /// The user's quadrant texts, with the defaults for the texts that the user did not set.
    public func quadrantNames() throws -> QuadrantNames {
        var names = QuadrantNames()
        for label in try quadrantLabels().sorted(by: { $0.modifiedAt < $1.modifiedAt }) {
            guard let quadrant = label.quadrant else { continue }
            for text in QuadrantText.allCases {
                if let value = label[text] { names[quadrant, text] = value }
            }
        }
        return names
    }

    /// Sets one text of a quadrant. Throws for an empty text or a title in use (`QuadrantNames.set`).
    public func setQuadrantText(_ value: String, _ quadrant: Quadrant, _ text: QuadrantText) throws {
        var names = try quadrantNames()
        try names.set(value, quadrant, text)
        let label = try quadrantLabel(quadrant) ?? {
            let label = QuadrantLabel(quadrant: quadrant, modifiedAt: now())
            context.insert(label)
            return label
        }()
        label[text] = names[quadrant, text]
        label.modifiedAt = now()
        try context.save()
    }

    /// Resets one text of a quadrant to the default, or all three texts when `text` is `nil`.
    public func resetQuadrantText(_ quadrant: Quadrant, _ text: QuadrantText? = nil) throws {
        guard let label = try quadrantLabel(quadrant) else { return }
        for reset in text.map({ [$0] }) ?? QuadrantText.allCases { label[reset] = nil }
        if QuadrantText.allCases.allSatisfy({ label[$0] == nil }) {
            context.delete(label)
        } else {
            label.modifiedAt = now()
        }
        try context.save()
    }

    private func quadrantLabels() throws -> [QuadrantLabel] {
        try context.fetch(FetchDescriptor<QuadrantLabel>())
    }

    private func quadrantLabel(_ quadrant: Quadrant) throws -> QuadrantLabel? {
        try quadrantLabels().filter { $0.quadrantValue == quadrant.rawValue }
            .max { $0.modifiedAt < $1.modifiedAt }
    }

    // MARK: - Settings

    /// How the inspector opens in a new window. The default is `.shown`.
    public func inspectorStart() throws -> InspectorStart {
        try setting(.inspectorStart).flatMap(InspectorStart.init(rawValue:)) ?? .shown
    }

    /// `true` when a new window opens with the inspector shown.
    public func inspectorShownInNewWindow() throws -> Bool {
        try inspectorStart().shownInNewWindow(lastShown: inspectorLastShown())
    }

    /// The inspector state when the user last showed or hid it. `true` before the first change.
    public func inspectorLastShown() throws -> Bool {
        try setting(.inspectorLastShown) != "false"
    }

    public func setInspectorStart(_ start: InspectorStart) throws {
        try setSetting(.inspectorStart, start.rawValue)
    }

    /// Records the inspector state after the user shows or hides it, for `.lastState`.
    public func recordInspector(shown: Bool) throws {
        try setSetting(.inspectorLastShown, String(shown))
    }

    private func setSetting(_ key: SettingKey, _ value: String) throws {
        if let record = try settingRecord(key) {
            guard record.value != value else { return }
            record.value = value
            record.modifiedAt = now()
        } else {
            context.insert(Setting(key: key, value: value, modifiedAt: now()))
        }
        try context.save()
    }

    private func setting(_ key: SettingKey) throws -> String? {
        try settingRecord(key)?.value
    }

    private func settingRecord(_ key: SettingKey) throws -> Setting? {
        let raw = key.rawValue
        return try context.fetch(FetchDescriptor<Setting>(predicate: #Predicate { $0.key == raw }))
            .max { $0.modifiedAt < $1.modifiedAt }
    }

    // MARK: - CloudKit duplicates

    /// Merges rows that CloudKit made twice: tags with the same name (the oldest stays),
    /// items with the same `uuid` (the newest `modifiedAt` stays), and quadrant labels of the
    /// same quadrant (the newest stays, and gets the texts that only the others have), and
    /// settings with the same key (the newest stays). Returns the number removed.
    @discardableResult
    public func mergeDuplicates() throws -> Int {
        var removed = 0

        let tagsByName = Dictionary(grouping: try allTags(), by: \.name)
        for (_, tags) in tagsByName where tags.count > 1 {
            let ordered = tags.sorted { $0.createdAt < $1.createdAt }
            let keeper = ordered[0]
            for duplicate in ordered.dropFirst() {
                for item in duplicate.items ?? [] where !(item.tags ?? []).contains(where: { $0 === keeper }) {
                    item.tags = (item.tags ?? []) + [keeper]
                }
                context.delete(duplicate)
                removed += 1
            }
        }

        let itemsByID = Dictionary(grouping: try allItems(), by: \.uuid)
        for (_, items) in itemsByID where items.count > 1 {
            let ordered = items.sorted { $0.modifiedAt > $1.modifiedAt }
            let keeper = ordered[0]
            for duplicate in ordered.dropFirst() {
                for child in duplicate.children ?? [] { child.parent = keeper }
                for tag in duplicate.tags ?? [] where !(keeper.tags ?? []).contains(where: { $0 === tag }) {
                    keeper.tags = (keeper.tags ?? []) + [tag]
                }
                duplicate.children = []
                context.delete(duplicate)
                removed += 1
            }
        }

        let labelsByQuadrant = Dictionary(grouping: try quadrantLabels(), by: \.quadrantValue)
        for (_, labels) in labelsByQuadrant where labels.count > 1 {
            let ordered = labels.sorted { $0.modifiedAt > $1.modifiedAt }
            let keeper = ordered[0]
            for duplicate in ordered.dropFirst() {
                for text in QuadrantText.allCases where keeper[text] == nil { keeper[text] = duplicate[text] }
                context.delete(duplicate)
                removed += 1
            }
        }

        let settingsByKey = Dictionary(grouping: try context.fetch(FetchDescriptor<Setting>()), by: \.key)
        for (_, settings) in settingsByKey where settings.count > 1 {
            for duplicate in settings.sorted(by: { $0.modifiedAt > $1.modifiedAt }).dropFirst() {
                context.delete(duplicate)
                removed += 1
            }
        }

        if removed > 0 { try context.save() }
        return removed
    }

    // MARK: - Helpers

    public func descendants(of item: Item) -> [Item] {
        item.sortedChildren.flatMap { [$0] + descendants(of: $0) }
    }

    private func siblings(of parent: Item?) throws -> [Item] {
        if let parent { return parent.children ?? [] }
        return try allItems().filter { $0.parent == nil }
    }

    private func applyTags(_ item: Item, add: [String], remove: [String]) throws {
        let removeNames = Set(remove.map(Tag.normalize))
        var tags = (item.tags ?? []).filter { !removeNames.contains($0.name) }
        for name in add where !Tag.normalize(name).isEmpty {
            let tag = try tag(named: name)
            if !tags.contains(where: { $0 === tag }) { tags.append(tag) }
        }
        item.tags = tags
    }

    private func needsRenumber(_ sorted: [Item]) -> Bool {
        zip(sorted, sorted.dropFirst()).contains { $1.sortIndex - $0.sortIndex < 1e-6 }
    }

    private func commonPrefixLength(_ a: String, _ b: String) -> Int {
        zip(a, b).prefix { $0 == $1 }.count
    }
}
