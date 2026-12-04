import Foundation
import SwiftData

/// Undo and Redo for the changes that the apps make through `ItemRepository`.
///
/// SwiftData can record the changes of a context on an undo manager, but an Undo of a saved
/// change does not hold: the old values come back in memory, the context does not record
/// them as a change, so the next save writes nothing and the next read gets the new values
/// again (seen on macOS 27 for a quadrant change, a move and a delete). Each change in
/// rem is saved at once, so that Undo almost never worked.
///
/// So the apps do not give the context an undo manager. `record` keeps the values of all the
/// items before and after a change, and registers one Undo step that writes the old values
/// of the items that changed, and saves. The items are found by `uuid`, so a step stays
/// correct after the app makes a new context.
@MainActor
public final class ItemUndo {
    /// The window's undo manager. `nil` = no Undo steps.
    public var manager: UndoManager?
    /// The repository that a later Undo writes to. Set it again when the app makes a new context.
    public var repository: ItemRepository
    /// Called when an Undo or a Redo fails: the title (for example "Cannot Undo Move") and the error.
    public var failure: ((String, Error) -> Void)?

    public init(repository: ItemRepository) {
        self.repository = repository
    }

    /// Runs `body`, then registers one Undo step named `action` for the items that it changed.
    /// When `body` fails after a save, the step reverts the part that was saved.
    public func record<T>(_ action: String, _ body: () throws -> T) rethrows -> T {
        let before = try? repository.snapshot()
        defer {
            if let before, let after = try? repository.snapshot() {
                register(ItemChange(from: before, to: after), action)
            }
        }
        return try body()
    }

    private func register(_ change: ItemChange, _ action: String) {
        guard let manager, !change.isEmpty else { return }
        manager.registerUndo(withTarget: self) { undo in
            undo.revert(change, action)
        }
        manager.setActionName(action)
    }

    /// Writes the values before `change`. While the manager undoes, the step that this
    /// registers goes on the Redo stack, and the other way around.
    private func revert(_ change: ItemChange, _ action: String) {
        let redoing = manager?.isRedoing ?? false
        do {
            try repository.restore(change.before)
        } catch {
            failure?("Cannot \(redoing ? "Redo" : "Undo") \(action)", error)
        }
        register(change.reversed, action)
    }
}

/// The values of one item that an Undo puts back.
public struct ItemState: Equatable, Sendable {
    var title: String
    var notes: String
    var isCompleted: Bool
    var completedAt: Date?
    var dueDate: Date?
    var dueHasTime: Bool
    var urgent: Bool
    var important: Bool
    var rankValue: Int
    var sortIndex: Double
    var parent: UUID?
    /// Tag names, sorted.
    var tags: [String]
    var createdAt: Date
    var modifiedAt: Date
    var importedFrom: String?

    init(_ item: Item) {
        title = item.title
        notes = item.notes
        isCompleted = item.isCompleted
        completedAt = item.completedAt
        dueDate = item.dueDate
        dueHasTime = item.dueHasTime
        urgent = item.urgent
        important = item.important
        rankValue = item.rankValue
        sortIndex = item.sortIndex
        parent = item.parent?.uuid
        tags = item.tagNames
        createdAt = item.createdAt
        modifiedAt = item.modifiedAt
        importedFrom = item.importedFrom
    }
}

/// The values of all the items at one time, by `uuid`.
public struct ItemSnapshot: Equatable, Sendable {
    var items: [UUID: ItemState]
}

/// The items that one change made, changed or deleted: their values before and after.
/// A missing value (`nil`) is an item that did not exist.
public struct ItemChange: Equatable, Sendable {
    public internal(set) var before: [UUID: ItemState?]
    public internal(set) var after: [UUID: ItemState?]

    public init(from old: ItemSnapshot, to new: ItemSnapshot) {
        before = [:]
        after = [:]
        for id in Set(old.items.keys).union(new.items.keys) where old.items[id] != new.items[id] {
            before[id] = .some(old.items[id])
            after[id] = .some(new.items[id])
        }
    }

    public var isEmpty: Bool { before.isEmpty }

    /// The change that reverts this change.
    public var reversed: ItemChange {
        var change = self
        change.before = after
        change.after = before
        return change
    }
}

extension ItemRepository {
    /// The values of all the items now.
    public func snapshot() throws -> ItemSnapshot {
        // CloudKit can make an item two times; `mergeDuplicates` removes the second one later.
        ItemSnapshot(items: Dictionary(try allItems().map { ($0.uuid, ItemState($0)) },
                                       uniquingKeysWith: { first, _ in first }))
    }

    /// Writes `states`: makes the items that are missing, sets the values of the others, and
    /// deletes the items whose state is `nil`. Other items do not change. Saves.
    public func restore(_ states: [UUID: ItemState?]) throws {
        var byID = Dictionary(try allItems().map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        for case let (id, state?) in states where byID[id] == nil {
            let item = Item(title: state.title, uuid: id, createdAt: state.createdAt)
            context.insert(item)
            byID[id] = item
        }
        for case let (id, state?) in states {
            guard let item = byID[id] else { continue }
            item.title = state.title
            item.notes = state.notes
            item.isCompleted = state.isCompleted
            item.completedAt = state.completedAt
            item.dueDate = state.dueDate
            item.dueHasTime = state.dueHasTime
            item.urgent = state.urgent
            item.important = state.important
            item.rankValue = state.rankValue
            item.sortIndex = state.sortIndex
            item.parent = state.parent.flatMap { byID[$0] }
            item.tags = try state.tags.map { try tag(named: $0) }
            item.createdAt = state.createdAt
            item.importedFrom = state.importedFrom
            item.modifiedAt = state.modifiedAt
        }
        // Last: a delete also deletes the sub-items, and the loop above moved away the
        // sub-items that stay.
        for (id, state) in states where state == nil {
            if let item = byID[id], !item.isDeleted { context.delete(item) }
        }
        try context.save()
    }
}
