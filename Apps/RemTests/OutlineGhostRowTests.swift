import AppKit
import Foundation
import RemCore
import SwiftUI
import Testing
@testable import Rem

/// The outline in a real window. When a move took a selected row to another place, the list
/// kept the old view of that row on the screen, over the row at its new place: the titles of
/// two rows showed one on the other.
/// The tests run one at a time: each has a window, and the timers of one test fire in the
/// other.
@MainActor @Suite(.serialized)
struct OutlineGhostRowTests {
    enum Action {
        case new(after: Int)
        case type
        case select(Int)
        case dropOnto(Int, Int)
        case undo
        case redo
    }

    /// A window with the outline, a store with six items, and the items by number in order of
    /// creation.
    @MainActor final class Run {
        let store: AppStore
        let workspace: Workspace
        let window: NSWindow
        private var items: [Item] = []

        init() throws {
            let url = FileManager.default.temporaryDirectory
                .appending(path: "rem-tests-\(UUID().uuidString)").appending(path: "Rem.store")
            store = AppStore(environment: [StoreLocation.overrideVariable: url.path])
            let defaults = try #require(UserDefaults(suiteName: "rem-tests-\(UUID().uuidString)"))
            workspace = Workspace(store: store, defaults: defaults)
            workspace.sort = .priority
            // In the app, AppKit puts each event in its own undo group. Here, each step is
            // in its own group.
            let undoManager = UndoManager()
            undoManager.groupsByEvent = false
            store.undoManager = undoManager
            for i in 0..<6 {
                _ = try store.repo.add(NewItem(title: "item \(i)", quadrant: .eliminate, rank: .low))
            }
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 700),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.contentView = NSHostingView(rootView: OutlineView().environment(store)
                .environment(workspace).modelContext(store.context))
            window.makeKeyAndOrderFront(nil)
            update()
        }

        func item(_ n: Int) -> Item { items[n] }

        func apply(_ action: Action) {
            change(action)
            update()
        }

        private func change(_ action: Action) {
            if case .undo = action {
                store.undoManager?.undo()
                return
            }
            if case .redo = action {
                store.undoManager?.redo()
                return
            }
            store.undoManager?.beginUndoGrouping()
            defer { store.undoManager?.endUndoGrouping() }
            switch action {
            case .new(let after):
                // The steps were found by random edits: some name an item that is not made.
                // Then the new item goes after the selected item.
                if items.indices.contains(after) { workspace.selection = [items[after].uuid] }
                workspace.newItem(asChild: false)
            case .type:
                // Return in the title of a new item makes the next item.
                if let editor = window.firstResponder as? NSTextView {
                    editor.selectAll(nil)
                    editor.insertText("typed", replacementRange: editor.selectedRange())
                    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                }
            case .select(let n):
                if items.indices.contains(n) { workspace.selection = [items[n].uuid] }
            case .dropOnto(let a, let b):
                _ = workspace.drop([items[a].uuid.uuidString], onto: items[b])
            case .undo, .redo:
                break
            }
        }

        /// Lets the list show the change, and gives a number to each new item.
        private func update() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
            let known = Set(items.map(\.uuid))
            let all = ((try? store.repo.allItems()) ?? []).sorted { $0.createdAt < $1.createdAt }
            items += all.filter { !known.contains($0.uuid) }
        }

        /// Two row views at one place on the screen, or nil.
        var overlappingRows: String? {
            guard let table = find(NSTableView.self, in: window.contentView!) else { return "no table" }
            let rows = table.subviews.compactMap { $0 as? NSTableRowView }.filter { !$0.isHidden }
            for (i, a) in rows.enumerated() {
                for b in rows[(i + 1)...] {
                    let overlap = a.frame.intersection(b.frame)
                    if overlap.height > 2 && overlap.width > 2 {
                        return "rows \(table.row(for: a)) and \(table.row(for: b)) at y \(a.frame.minY)"
                    }
                }
            }
            return nil
        }

        private func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
            if let view = view as? T { return view }
            for sub in view.subviews { if let found = find(type, in: sub) { return found } }
            return nil
        }
    }

    /// The shortest steps found that showed the fault: many new items, then a drop of the
    /// selected row onto another row.
    static let steps: [Action] = [
        .new(after: 0), .new(after: 1), .type, .new(after: 5), .type, .type, .type, .type,
        .new(after: 15), .new(after: 20), .new(after: 3), .type, .new(after: 27), .new(after: 26),
        .new(after: 29), .type, .new(after: 12), .select(4), .select(1), .dropOnto(1, 22),
    ]

    private func play(_ steps: [Action], in run: Run) {
        for step in steps {
            run.apply(step)
            #expect(run.overlappingRows == nil, "after \(step)")
        }
    }

    @Test func aDropOfTheSelectedRowOntoARowLeavesNoOldRowOnTheScreen() throws {
        let run = try Run()
        defer { run.window.orderOut(nil) }
        play(Self.steps, in: run)
        #expect(run.item(1).parent === run.item(22))
        #expect(run.workspace.selection == [run.item(1).uuid])
    }

    /// Undo and Redo of the drop move the selected row back and again. The row stays selected.
    @Test func undoAndRedoOfTheDropLeaveNoOldRowOnTheScreen() throws {
        let run = try Run()
        defer { run.window.orderOut(nil) }
        play(Array(Self.steps.dropLast()), in: run)
        let oldParent = run.item(1).parent?.uuid
        let newParent = run.item(22).uuid
        play([Self.steps.last!], in: run)
        for (step, parent) in [(Action.undo, oldParent), (.redo, newParent), (.undo, oldParent)] {
            play([step], in: run)
            #expect(run.item(1).parent?.uuid == parent, "after \(step)")
            #expect(run.workspace.selection == [run.item(1).uuid], "after \(step)")
        }
    }
}
