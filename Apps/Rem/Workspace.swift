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
    /// The order of the outline (View ▸ Sort By). Each change is kept for the next launch.
    var sort: ItemSort {
        didSet { sort.save(to: defaults) }
    }
    @ObservationIgnored private let defaults: UserDefaults

    init(store: AppStore,
         defaults: UserDefaults = UserDefaults(suiteName: StoreLocation.defaultAppGroup) ?? .standard) {
        self.store = store
        self.defaults = defaults
        showInspector = store.inspectorShownInNewWindow
        sort = ItemSort.resolve(defaults: defaults)
        observeUndo()
    }

    isolated deinit {
        undoObservers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Changes to the next order (⌃⌘S).
    func cycleSort() {
        sort = sort.next
    }

    var currentFilter: ItemFilter { filter ?? .all }

    private var repo: ItemRepository { store.repo }

    /// The selected items, in no set order.
    var selectedItems: [Item] { items(withUUIDs: selection) }

    private func items(withUUIDs ids: Set<UUID>) -> [Item] {
        (try? repo.items(withIDs: ids)) ?? []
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
    /// A `quadrant` puts the new item in that quadrant, in place of the view's quadrant.
    func newItem(asChild: Bool, quadrant: Quadrant? = nil) {
        if currentFilter == .done { filter = .all }
        var values = currentFilter.newItem(title: "New Item")
        if let quadrant { values.quadrant = quadrant }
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

    /// A `rem://` link, for example from the desktop widgets. An item link shows the item:
    /// the view changes to All, its ancestors open, and it is the only selected item. A
    /// new-item link makes a top-level item at the end of the view, ready to type its title.
    func open(_ link: RemLink) {
        switch link {
        case .app:
            break
        case .item(let id):
            guard let item = try? repo.item(withID: id) else { return }
            filter = .all
            collapsed.subtract(item.ancestors.map(\.uuid))
            selection = [item.uuid]
        case .newItem(let quadrant):
            if let quadrant, filter != .quadrant(quadrant) { filter = .all }
            selection = []
            newItem(asChild: false, quadrant: quadrant)
        }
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
        let tops = ItemRepository.tops(of: items)
        store.perform(tops.count == 1 ? "Delete Item" : "Delete Items") { repo in
            for item in tops { try repo.delete(item) }
        }
        selection = []
    }

    // MARK: - Structure

    /// The rows on the screen at the level of `item`, in the order on the screen: the
    /// view's top-level rows when `item` is one of them, else the sub-items of its parent.
    private func siblings(of item: Item) -> [Item] {
        let roots = currentFilter.roots((try? repo.allItems()) ?? [], sort: sort, now: repo.now(),
                                        calendar: repo.calendar)
        if roots.contains(where: { $0 === item }) { return roots }
        guard let parent = item.parent else { return [] }
        return currentFilter.children(of: parent, now: repo.now(), calendar: repo.calendar)
    }

    /// Makes the item the last sub-item of the item above it.
    func indent() {
        guard let item = selectedItem else { return }
        let level = siblings(of: item)
        guard let index = level.firstIndex(where: { $0 === item }), index > 0 else { return }
        let newParent = level[index - 1]
        movingRows("Indent") { try $0.move(item, to: .under(newParent)) }
        collapsed.remove(newParent.uuid)
    }

    /// Makes the item the next sibling of its parent.
    func outdent() {
        guard let item = selectedItem, let parent = item.parent else { return }
        movingRows("Outdent") { try $0.move(item, to: .after(parent)) }
    }

    /// The selected item, and the row on the screen that Move Up or Move Down passes. Nil when
    /// that row does not tie in the order: then a change of manual order does not show.
    private func moveTarget(up: Bool) -> (item: Item, neighbor: Item)? {
        guard let item = selectedItem else { return nil }
        let level = siblings(of: item)
        guard let index = level.firstIndex(where: { $0 === item }) else { return nil }
        let target = up ? index - 1 : index + 1
        // A move changes the manual order among the sub-items of one parent. Sub-items show in
        // manual order; a top-level row shows the change only when it ties in the order. Done
        // has its own order.
        guard currentFilter.usesSort, level.indices.contains(target), level[target].parent === item.parent,
              sort.ties(item, level[target]) else { return nil }
        return (item, level[target])
    }

    var canMoveUp: Bool { moveTarget(up: true) != nil }
    var canMoveDown: Bool { moveTarget(up: false) != nil }

    func moveUp() {
        guard let (item, neighbor) = moveTarget(up: true) else { return }
        movingRows("Move Up") { try $0.move(item, to: .before(neighbor)) }
    }

    func moveDown() {
        guard let (item, neighbor) = moveTarget(up: false) else { return }
        movingRows("Move Down") { try $0.move(item, to: .after(neighbor)) }
    }

    // MARK: - Priority

    /// Moves items to a quadrant (⌘1 to ⌘4, the menus, and a drop on the sidebar).
    @discardableResult
    func move(_ ids: Set<UUID>, to quadrant: Quadrant) -> Bool {
        let items = self.items(withUUIDs: ids)
        guard !items.isEmpty else { return false }
        movingRows("Move to \(store.names.title(quadrant))") { try $0.moveToQuadrant(items, quadrant) }
        return true
    }

    /// Raises or lowers the rank of each item by one step (⌃⌘↑ and ⌃⌘↓, and the menus).
    func changeRank(_ ids: Set<UUID>, up: Bool) {
        let items = self.items(withUUIDs: ids)
        guard !items.isEmpty else { return }
        movingRows(up ? "Raise Rank" : "Lower Rank") { try $0.stepRank(items, up: up) }
    }

    func moveToTopLevel(_ item: Item) {
        movingRows("Move to Top Level") { try $0.move(item, to: .under(nil)) }
    }

    /// Does a change that moves rows of the outline to other places, with `store.perform`.
    /// When a selected row moves, the list on macOS can keep the old view of that row on the
    /// screen, over the row at its new place. Thus the selection is empty while the list shows
    /// the change. The name of the action is kept, so that an Undo or Redo of it does the same.
    @discardableResult
    private func movingRows<T>(_ action: String, _ body: (ItemRepository) throws -> T) -> T? {
        rowMoveActions.insert(action)
        let restore = clearSelectionForMove()
        defer { restore() }
        return store.perform(action, body)
    }

    /// Names of the actions that moved rows, for the Undo and Redo of them.
    @ObservationIgnored private var rowMoveActions: Set<String> = []
    @ObservationIgnored private var undoObservers: [NSObjectProtocol] = []
    /// Puts back the selection of an Undo or Redo of a row move.
    @ObservationIgnored private var restoreAfterUndo: (() -> Void)?

    /// Empties the selection. The function that it gives puts the selection back after the
    /// list has shown the change: SwiftUI updates the list at the end of this pass of the run
    /// loop, and a timer fires in a later pass. A selection that the user makes in that time
    /// stays.
    private func clearSelectionForMove() -> () -> Void {
        let kept = selection
        guard !kept.isEmpty else { return {} }
        selection = []
        return {
            Timer.scheduledTimer(withTimeInterval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.selection.isEmpty else { return }
                    self.selection = kept
                }
            }
        }
    }

    /// An Undo or Redo of a row move moves rows too. Other Undo and Redo actions, for example
    /// of typing in a title, keep the selection.
    private func observeUndo() {
        let center = NotificationCenter.default
        for (name, isUndo) in [(Notification.Name.NSUndoManagerWillUndoChange, true),
                               (.NSUndoManagerWillRedoChange, false)] {
            undoObservers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                guard let manager = note.object as? UndoManager else { return }
                MainActor.assumeIsolated {
                    guard let self, manager === self.store.undoManager,
                          self.rowMoveActions.contains(isUndo ? manager.undoActionName : manager.redoActionName)
                    else { return }
                    self.restoreAfterUndo = self.clearSelectionForMove()
                }
            })
        }
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            undoObservers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let restore = self.restoreAfterUndo else { return }
                    self.restoreAfterUndo = nil
                    restore()
                }
            })
        }
    }

    // MARK: - Drag and drop

    /// The items that a drag moves. A drag of a selected row moves the selection, as in the
    /// Finder; a drag of a row that is not selected moves only that row.
    private func dragged(_ ids: [String]) -> Set<UUID> {
        let uuids = Set(ids.compactMap(UUID.init(uuidString:)))
        return uuids.isDisjoint(with: selection) ? uuids : uuids.union(selection)
    }

    /// The dragged items. An item under another dragged item goes with its ancestor.
    private func draggedItems(_ ids: [String]) -> [Item] {
        ItemRepository.tops(of: items(withUUIDs: dragged(ids)))
    }

    /// A drop on a quadrant in the sidebar: the dragged items move to that quadrant.
    func drop(_ ids: [String], on quadrant: Quadrant) -> Bool {
        move(dragged(ids), to: quadrant)
    }

    /// A drop on a row: the dragged items become its last sub-items.
    func drop(_ ids: [String], onto target: Item) -> Bool {
        let moved = draggedItems(ids).filter { $0 !== target && !target.hasAncestor($0) }
        guard !moved.isEmpty else { return false }
        movingRows("Move") { repo in
            for item in moved { try repo.move(item, to: .under(target)) }
        }
        collapsed.remove(target.uuid)
        return true
    }

    /// The top-level rows of the outline, in sections (see `ItemFilter.sections`).
    var sections: [ItemSection] {
        currentFilter.sections((try? repo.allItems()) ?? [], sort: sort, now: repo.now(), calendar: repo.calendar)
    }

    /// A drop between the top-level rows of one section, at `offset` in its rows. In a quadrant
    /// section, the dragged items move there and get the priority of that place (see
    /// `ItemRepository.drop`). Other sections do not take a drop between rows: there, a change
    /// of manual order does not show.
    @discardableResult
    func drop(_ ids: [String], at offset: Int, in section: ItemSection) -> Bool {
        guard let quadrant = section.quadrant else { return false }
        let moved = draggedItems(ids)
        guard !moved.isEmpty else { return false }
        movingRows("Move to \(store.names.title(quadrant))") {
            try $0.drop(moved, at: offset, in: quadrant, rows: section.items)
        }
        return true
    }

    /// A drop between sub-items of one parent: the dragged items go to that place.
    func drop(_ ids: [String], at offset: Int, among level: [Item], of parent: Item) {
        let moved = draggedItems(ids)
        guard !moved.isEmpty else { return }
        movingRows("Move") { try $0.drop(moved, at: offset, among: level, of: parent) }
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
