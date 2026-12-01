import CoreData
import Foundation
import Observation
import RemCore
import SwiftData

/// A message for the user, shown as an alert.
struct AppMessage: Identifiable {
    let id = UUID()
    var title: String
    var text: String
}

/// The store for the iPhone app, and the item actions that more than one view uses.
///
/// The views read the items with `@Query` on the main context. CloudKit merges the changes of
/// the other devices into that context, so the views show them with no reload. Each change
/// goes through `ItemRepository`, which saves at once.
@Observable
final class PhoneStore {
    let container: ModelContainer
    let repo: ItemRepository
    let syncsWithICloud: Bool
    var message: AppMessage?
    /// The user's quadrant texts. Read again after each CloudKit import.
    private(set) var names = QuadrantNames()

    /// An item to complete that has open sub-items: the app asks first.
    var confirmComplete: Item?
    /// An item to delete that has sub-items: the app asks first.
    var confirmDelete: Item?
    /// The item whose priority the user changes from a swipe action.
    var prioritize: Item?
    /// The screens on the navigation stack: the item whose details show.
    var path: [Item] = []

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    var context: ModelContext { container.mainContext }

    /// The window's undo manager (shake to undo). The context records its changes there.
    var undoManager: UndoManager? {
        get { context.undoManager }
        set { context.undoManager = newValue }
    }

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let location: StoreLocation
        let storePath: String
        if let override = environment[StoreLocation.overrideVariable], !override.isEmpty {
            let url = URL(fileURLWithPath: (override as NSString).expandingTildeInPath)
            location = .file(url)
            storePath = url.path
            syncsWithICloud = false
        } else {
            let url = StoreLocation.sharedStoreURL()
            location = .cloudSynced(url, containerIdentifier: RemIdentifiers.cloudKitContainer)
            storePath = url.path
            syncsWithICloud = true
        }

        var openError: String?
        do {
            container = try RemStore.makeContainer(location)
        } catch {
            openError = "Rem cannot open its store at \(storePath): \(error.localizedDescription) "
                + "Changes are not kept until this is fixed."
            container = try! RemStore.makeContainer(.inMemory)
        }
        repo = ItemRepository(context: container.mainContext)
        if let openError { message = AppMessage(title: "Cannot Open the Store", text: openError) }
        afterImport()
        startObserving()
    }

    // MARK: - Changes

    /// Runs `body` with the repository. An error shows as an alert.
    @discardableResult
    func perform<T>(_ action: String, _ body: (ItemRepository) throws -> T) -> T? {
        do {
            let result = try body(repo)
            undoManager?.setActionName(action)
            return result
        } catch {
            message = AppMessage(title: "Cannot \(action)", text: error.localizedDescription)
            return nil
        }
    }

    func add(_ new: NewItem) {
        perform("Add Item") { try $0.add(new) }
    }

    /// Completes an open item, or opens a completed item again. An item with open sub-items
    /// asks first (`confirmComplete`).
    func toggleComplete(_ item: Item) {
        if item.isCompleted {
            perform("Open Item") { try $0.uncomplete(item) }
        } else if repo.descendants(of: item).contains(where: { !$0.isCompleted }) {
            confirmComplete = item
        } else {
            perform("Complete Item") { try $0.complete(item) }
        }
    }

    func completeConfirmed() {
        guard let item = confirmComplete else { return }
        confirmComplete = nil
        perform("Complete Item") { try $0.complete(item, withChildren: true) }
    }

    /// Deletes an item. An item with sub-items asks first (`confirmDelete`).
    func requestDelete(_ item: Item) {
        if (item.children ?? []).isEmpty {
            delete(item)
        } else {
            confirmDelete = item
        }
    }

    func deleteConfirmed() {
        guard let item = confirmDelete else { return }
        confirmDelete = nil
        delete(item)
    }

    /// Deletes the item and all its sub-items, with no question.
    func delete(_ item: Item) {
        perform("Delete Item") { try $0.delete(item) }
    }

    /// The number of sub-items at every level, for the delete question.
    func descendantCount(of item: Item) -> Int {
        repo.descendants(of: item).count
    }

    /// The number of open sub-items at every level, for the complete question.
    func openDescendantCount(of item: Item) -> Int {
        repo.descendants(of: item).filter { !$0.isCompleted }.count
    }

    func move(_ item: Item, to quadrant: Quadrant) {
        guard item.quadrant != quadrant else { return }
        perform("Move to \(names.title(quadrant))") { try $0.moveToQuadrant([item], quadrant) }
    }

    // MARK: - Drag and drop

    /// The items of a drag, by `Item.uuid` text.
    private func dragged(_ ids: [String]) -> [Item] {
        (try? repo.items(withIDs: Set(ids.compactMap(UUID.init(uuidString:))))) ?? []
    }

    /// A drop between the rows of a quadrant section, at `offset` in its rows: the items move
    /// there and get the priority of that place (see `ItemRepository.drop`). The other
    /// sections take no drop: their order does not change.
    @discardableResult
    func drop(_ ids: [String], at offset: Int, in section: ItemSection) -> Bool {
        guard let quadrant = section.quadrant else { return false }
        let items = dragged(ids)
        guard !items.isEmpty else { return false }
        perform("Move to \(names.title(quadrant))") {
            try $0.drop(items, at: offset, in: quadrant, rows: section.items)
        }
        return true
    }

    /// A drop between the sub-items of `parent`: the items go to that place.
    func drop(_ ids: [String], at offset: Int, among level: [Item], of parent: Item) {
        let items = dragged(ids)
        guard !items.isEmpty else { return }
        perform("Move") { try $0.drop(items, at: offset, among: level, of: parent) }
    }

    func setRank(_ item: Item, _ rank: Rank) {
        guard item.rank != rank else { return }
        perform("Change Rank") { try $0.setRank([item], rank) }
    }

    func stepRank(_ item: Item, up: Bool) {
        perform(up ? "Raise Rank" : "Lower Rank") { try $0.stepRank([item], up: up) }
    }

    /// Saves a title that the user typed. "Buy cereal #Groceries" is the title "Buy cereal"
    /// and the tag `groceries`. An empty title is not saved. Returns the title to show.
    @discardableResult
    func rename(_ item: Item, to text: String) -> String {
        guard item.modelContext != nil, !item.isDeleted else { return text }
        let (title, tags) = TitleParser.split(text)
        if !title.isEmpty, item.isChanged(byTitle: title, tags: tags) {
            perform("Rename Item") { try $0.edit(item, title: title, addingTags: tags) }
        }
        return item.title
    }

    func setNotes(_ item: Item, _ notes: String) {
        guard item.modelContext != nil, !item.isDeleted, notes != item.notes else { return }
        perform("Change Notes") { try $0.edit(item, notes: notes) }
    }

    /// Sets or removes the due date. `hasTime == false` is an all-day date.
    func setDue(_ item: Item, _ date: Date?, hasTime: Bool) {
        perform("Change Due Date") { try $0.edit(item, dueDate: .some(date), dueHasTime: hasTime) }
    }

    // MARK: - Sync

    /// CloudKit can make a row two times; merge them, and read the quadrant texts again.
    private func afterImport() {
        _ = try? repo.mergeDuplicates()
        let new = (try? repo.quadrantNames()) ?? QuadrantNames()
        if new != names { names = new }
    }

    private func save() {
        do { try context.save() } catch {
            message = AppMessage(title: "Cannot Save", text: error.localizedDescription)
        }
    }

    private func startObserving() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, event.endDate != nil, event.succeeded else { return }
            MainActor.assumeIsolated { self?.afterImport() }
        })
        // An undo changes the context; save it, as every other change is saved at once.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.save() }
            })
        }
    }
}
