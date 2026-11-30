import AppKit
import Foundation
import Observation
import RemCore
import RemPrint
import SwiftData

/// The state of the main window, and the item actions of its toolbar, menus and keys.
@Observable
final class Workspace {
    let store: AppStore
    /// The sidebar selection.
    var filter: ItemFilter? = .all
    /// Selected items, by `Item.uuid`.
    var selection: Set<UUID> = []
    /// Items with sub-items that are closed in the outline. All others are open.
    var collapsed: Set<UUID> = []
    /// The row whose title field gets the keyboard focus.
    var focusedTitle: UUID?
    /// The item made last with New Item. Return in its title makes the next one.
    var newItemID: UUID?
    /// Set from the setting when the window opens. Each change is recorded, for a new window
    /// with the setting "As last time". The toggle, the menu and a drag of the inspector edge
    /// all come here.
    var showInspector: Bool {
        didSet { if showInspector != oldValue { store.recordInspector(shown: showInspector) } }
    }
    /// The width of the outline column now.
    @ObservationIgnored var outlineWidth: CGFloat = 0
    /// The main window. Set by `WindowReader`.
    @ObservationIgnored weak var window: NSWindow?
    /// An item to complete that has open sub-items: the window asks first.
    var confirmComplete: Item?

    init(store: AppStore) {
        self.store = store
        showInspector = store.inspectorShownInNewWindow
    }

    var currentFilter: ItemFilter { filter ?? .all }

    private var repo: ItemRepository { store.repo }

    /// The selected items, in no set order.
    var selectedItems: [Item] {
        guard !selection.isEmpty else { return [] }
        return ((try? repo.allItems()) ?? []).filter { selection.contains($0.uuid) }
    }

    /// The selected item, when exactly one is selected.
    var selectedItem: Item? {
        selection.count == 1 ? selectedItems.first : nil
    }

    // MARK: - Inspector

    /// Shows or hides the inspector. When the outline does not have the width for the inspector,
    /// the window first gets wider by the missing width. Without this, the split view collapses
    /// the sidebar for a moment while the inspector opens, and the full window jumps.
    func toggleInspector() {
        if !showInspector, let window {
            let missing = Layout.inspectorIdeal + Layout.outlineMin - outlineWidth
            if missing > 0 { window.widen(by: ceil(missing)) }
        }
        showInspector.toggle()
    }

    // MARK: - New items

    /// Makes an item after the selected item (same parent), or under it with `asChild`.
    func newItem(asChild: Bool) {
        if currentFilter == .done { filter = .all }
        let values = currentFilter.newItem(title: "New Item")
        let anchor = selectedItem
        let item: Item? = store.perform("Add Item") { repo in
            if asChild, let parent = anchor {
                return try repo.add(values, parent: parent)
            }
            let item = try repo.add(values, parent: anchor?.parent)
            if let anchor { try repo.move(item, to: .after(anchor)) }
            return item
        }
        guard let item else { return }
        if asChild, let anchor { collapsed.remove(anchor.uuid) }
        selection = [item.uuid]
        newItemID = item.uuid
        focusedTitle = item.uuid
    }

    // MARK: - Links

    /// A `rem://` link, for example from the desktop widget. An item link shows the item:
    /// the view changes to All, its ancestors open, and it is the only selected item.
    func open(_ link: RemLink) {
        guard case .item(let id) = link, let item = try? repo.item(withID: id) else { return }
        filter = .all
        collapsed.subtract(item.ancestors.map(\.uuid))
        selection = [item.uuid]
    }

    // MARK: - Completion

    func toggleComplete(_ item: Item) {
        if item.isCompleted {
            store.perform("Open Item") { try $0.uncomplete(item) }
        } else if !store.openDescendants(of: item).isEmpty {
            confirmComplete = item
        } else {
            store.perform("Complete Item") { try $0.complete(item) }
        }
    }

    func toggleCompleteSelection() {
        for item in selectedItems { toggleComplete(item) }
    }

    func completeConfirmed() {
        guard let item = confirmComplete else { return }
        confirmComplete = nil
        store.perform("Complete Item") { try $0.complete(item, withChildren: true) }
    }

    // MARK: - Delete

    func deleteSelection() {
        let items = selectedItems
        guard !items.isEmpty else { return }
        // An item under another selected item goes with its ancestor.
        let tops = items.filter { item in !items.contains { item !== $0 && item.hasAncestor($0) } }
        store.perform(tops.count == 1 ? "Delete Item" : "Delete Items") { repo in
            for item in tops { try repo.delete(item) }
        }
        selection = []
    }

    // MARK: - Structure

    /// Sub-items shown at the level of `item`, in manual order.
    private func siblings(of item: Item) -> [Item] {
        if let parent = item.parent { return repo.visibleChildren(of: parent) }
        return (try? repo.roots()) ?? []
    }

    /// Makes the item the last sub-item of the item above it.
    func indent() {
        guard let item = selectedItem else { return }
        let level = siblings(of: item)
        guard let index = level.firstIndex(where: { $0 === item }), index > 0 else { return }
        let newParent = level[index - 1]
        store.perform("Indent") { try $0.move(item, to: .under(newParent)) }
        collapsed.remove(newParent.uuid)
    }

    /// Makes the item the next sibling of its parent.
    func outdent() {
        guard let item = selectedItem, let parent = item.parent else { return }
        store.perform("Outdent") { try $0.move(item, to: .after(parent)) }
    }

    func moveUp() {
        guard let item = selectedItem else { return }
        let level = siblings(of: item)
        guard let index = level.firstIndex(where: { $0 === item }), index > 0 else { return }
        store.perform("Move Up") { try $0.move(item, to: .before(level[index - 1])) }
    }

    func moveDown() {
        guard let item = selectedItem else { return }
        let level = siblings(of: item)
        guard let index = level.firstIndex(where: { $0 === item }), index + 1 < level.count else { return }
        store.perform("Move Down") { try $0.move(item, to: .after(level[index + 1])) }
    }

    func moveToTopLevel(_ item: Item) {
        store.perform("Move to Top Level") { try $0.move(item, to: .under(nil)) }
    }

    // MARK: - Drag and drop

    private func items(withIDs ids: [String]) -> [Item] {
        let uuids = Set(ids.compactMap(UUID.init(uuidString:)))
        return ((try? repo.allItems()) ?? []).filter { uuids.contains($0.uuid) }
    }

    /// A drop on a row: the dragged items become its last sub-items.
    func drop(_ ids: [String], onto target: Item) -> Bool {
        let moved = items(withIDs: ids).filter { $0 !== target }
        guard !moved.isEmpty else { return false }
        store.perform("Move") { repo in
            for item in moved { try repo.move(item, to: .under(target)) }
        }
        collapsed.remove(target.uuid)
        return true
    }

    /// A drop between rows of one level: the dragged items go to that place.
    func drop(_ ids: [String], at offset: Int, in level: [Item], parent: Item?) {
        let moved = items(withIDs: ids)
        guard !moved.isEmpty else { return }
        store.perform("Move") { repo in
            // Before the row at `offset`, else after the last row, else under the parent.
            let anchor = level.indices.contains(offset) ? level[offset] : nil
            for item in moved where item !== anchor {
                if let anchor {
                    try repo.move(item, to: .before(anchor))
                } else if let last = level.last, last !== item {
                    try repo.move(item, to: .after(last))
                } else {
                    try repo.move(item, to: .under(parent))
                }
            }
        }
    }

    // MARK: - Print

    /// Prints all the items in the current view (a quadrant, a tag, or the grid).
    /// The selection has no effect.
    func printView() {
        do {
            send(try .view(currentFilter, repo: repo, names: store.names))
        } catch {
            store.message = AppMessage(title: "Cannot Print", text: error.localizedDescription)
        }
    }

    /// Prints only the selected items.
    func printSelection() {
        guard !selection.isEmpty else { return }
        send(.selection(selectedItems))
    }

    private func send(_ job: PrintJob) {
        let printer = PrinterSettings.resolve()
        let store = store
        Task {
            do {
                let count = try await LabelPrinter.send(job, to: printer)
                Notifier.shared.post(title: "Printed",
                                     body: "Sent \(count) line(s) to \(printer.host):\(printer.port).")
            } catch {
                store.message = AppMessage(title: "Cannot Print", text: error.localizedDescription)
            }
        }
    }
}

extension NSWindow {
    /// Makes the window wider. The left edge stays, unless the screen does not have the space.
    func widen(by amount: CGFloat) {
        var frame = self.frame
        frame.size.width += amount
        if let visible = screen?.visibleFrame {
            frame.size.width = min(frame.width, visible.width)
            if frame.maxX > visible.maxX { frame.origin.x = max(visible.minX, visible.maxX - frame.width) }
        }
        setFrame(frame, display: true)
    }
}
