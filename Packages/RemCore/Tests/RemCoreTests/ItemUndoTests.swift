import Foundation
import SwiftData
import Testing
@testable import RemCore

/// Undo and Redo through `ItemUndo`. Each check reads the store with a new context, because
/// SwiftData's own Undo showed the old values in memory and kept the new values in the store.
@MainActor
struct ItemUndoTests {
    /// A store file (as in the apps), a repository, and an undo manager with no event groups.
    @MainActor final class History {
        let container: ModelContainer
        let repo: ItemRepository
        let undo: ItemUndo
        let manager = UndoManager()
        var failures: [String] = []

        init() throws {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("ItemUndoTests-\(UUID()).store")
            container = try RemStore.makeContainer(.file(url))
            let context = ModelContext(container)
            context.autosaveEnabled = false
            repo = ItemRepository(context: context)
            undo = ItemUndo(repository: repo)
            manager.groupsByEvent = false
            undo.manager = manager
            undo.failure = { [unowned self] title, _ in self.failures.append(title) }
        }

        /// One user action: one undo group, as one event of the app.
        @discardableResult
        func perform<T>(_ action: String, _ body: (ItemRepository) throws -> T) throws -> T {
            manager.beginUndoGrouping()
            defer { manager.endUndoGrouping() }
            return try undo.record(action) { try body(repo) }
        }

        func add(_ title: String, under parent: Item? = nil, tags: [String] = []) throws -> Item {
            try perform("Add") { try $0.add(NewItem(title: title, tags: tags), parent: parent) }
        }

        /// The items in the store, read with a new context: "title quadrant parent tags done".
        func stored() throws -> [String] {
            try ModelContext(container).fetch(FetchDescriptor<Item>()).map { item in
                [item.title, "\(item.quadrant)", item.parent?.title ?? "-",
                 item.tagNames.joined(separator: ","), item.isCompleted ? "done" : "open"]
                    .joined(separator: " ")
            }.sorted()
        }
    }

    /// Undo puts back the stored state before `change`, Redo the state after it, and a second
    /// Undo the state before it again.
    private func check(_ history: History, _ action: String, _ change: (ItemRepository) throws -> Void) throws {
        let before = try history.stored()
        try history.perform(action, change)
        let after = try history.stored()
        #expect(after != before, "the change did nothing")
        #expect(history.manager.undoActionName == action)

        history.manager.undo()
        #expect(try history.stored() == before, "after Undo")
        #expect(history.manager.redoActionName == action)
        history.manager.redo()
        #expect(try history.stored() == after, "after Redo")
        history.manager.undo()
        #expect(try history.stored() == before, "after the second Undo")
        #expect(history.failures.isEmpty)
    }

    @Test func undoOfAMoveToAQuadrantHolds() throws {
        let h = try History()
        let item = try h.add("a")
        try check(h, "Move to PLAN") { try $0.moveToQuadrant([item], .plan) }
    }

    @Test func undoOfAMoveUnderAnItemHolds() throws {
        let h = try History()
        let a = try h.add("a")
        let b = try h.add("b")
        try check(h, "Indent") { try $0.move(b, to: .under(a)) }
    }

    @Test func undoOfADeleteBringsBackTheItemAndItsSubItems() throws {
        let h = try History()
        let a = try h.add("a", tags: ["home"])
        _ = try h.add("child", under: a)
        _ = try h.add("other")
        try check(h, "Delete Item") { try $0.delete(a) }
    }

    @Test func undoOfANewItemRemovesIt() throws {
        let h = try History()
        _ = try h.add("a")
        try check(h, "New Item") { try $0.add(NewItem(title: "b")) }
    }

    @Test func undoOfARenameRemovesTheNewTag() throws {
        let h = try History()
        let a = try h.add("a")
        try check(h, "Rename Item") { try $0.edit(a, title: "b", addingTags: ["work"]) }
    }

    @Test func undoOfACompleteWithSubItemsOpensThemAll() throws {
        let h = try History()
        let a = try h.add("a")
        _ = try h.add("child", under: a)
        try check(h, "Complete Item") { try $0.complete(a, withChildren: true) }
    }

    @Test func aChangeThatWritesNothingGivesNoUndoStep() throws {
        let h = try History()
        _ = try h.add("a")
        h.manager.removeAllActions()
        try h.undo.record("Nothing") { _ = try h.repo.allItems() }
        #expect(!h.manager.canUndo)
    }

    @Test func undoWorksInANewContext() throws {
        let h = try History()
        let item = try h.add("a")
        try h.perform("Move to PLAN") { try $0.moveToQuadrant([item], .plan) }
        // As the app's reload: the step finds the item by its uuid in the new context.
        let context = ModelContext(h.container)
        context.autosaveEnabled = false
        h.undo.repository = ItemRepository(context: context)
        h.manager.undo()
        let stored = try h.stored()
        #expect(stored == ["a delegate -  open"])
        #expect(h.failures.isEmpty)
    }
}
