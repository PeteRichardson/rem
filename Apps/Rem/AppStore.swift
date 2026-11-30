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

/// The store for the whole app: one container, and the context that the views use.
///
/// The CLI writes the same store file from another process. An open SwiftData context does
/// not see those changes, so the app makes a new context when the CLI signals a change
/// (`StoreChangeSignal`) or when CloudKit has imported changes.
@Observable
final class AppStore {
    let container: ModelContainer
    private(set) var context: ModelContext
    private(set) var repo: ItemRepository
    /// Where the store is, for Settings.
    let storePath: String
    let syncsWithICloud: Bool
    var message: AppMessage?
    /// The user's quadrant texts. Read again on each reload, so a change in the CLI or on
    /// another device shows here.
    private(set) var names = QuadrantNames()

    /// The window's undo manager. The context records its changes there.
    var undoManager: UndoManager? {
        didSet { context.undoManager = undoManager }
    }

    /// The context before the last reload. Views can still hold its items for a moment.
    @ObservationIgnored private var previousContext: ModelContext?
    @ObservationIgnored private var signalObserver: StoreChangeObserver?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var reloadTask: Task<Void, Never>?

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let location: StoreLocation
        if let path = environment[StoreLocation.overrideVariable], !path.isEmpty {
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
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
        let container: ModelContainer
        do {
            container = try RemStore.makeContainer(location)
        } catch {
            openError = "Rem cannot open its store at \(storePath): \(error.localizedDescription) "
                + "Changes are not kept until this is fixed."
            container = try! RemStore.makeContainer(.inMemory)
        }
        self.container = container
        let context = Self.makeContext(container)
        self.context = context
        repo = ItemRepository(context: context)
        if let openError { message = AppMessage(title: "Cannot Open the Store", text: openError) }
        _ = try? repo.mergeDuplicates()
        refreshNames()
        startObserving()
    }

    private static func makeContext(_ container: ModelContainer) -> ModelContext {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        return context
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

    func save() {
        do { try context.save() } catch {
            message = AppMessage(title: "Cannot Save", text: error.localizedDescription)
        }
    }

    /// Makes a new context, so that the views show the changes of other processes.
    func reload() {
        try? context.save()
        undoManager?.removeAllActions()
        previousContext = context
        context = Self.makeContext(container)
        context.undoManager = undoManager
        repo = ItemRepository(context: context)
        _ = try? repo.mergeDuplicates()
        refreshNames()
    }

    private func refreshNames() {
        // Set only on a change: each reload would otherwise redraw every view that shows a name.
        let new = (try? repo.quadrantNames()) ?? QuadrantNames()
        if new != names { names = new }
    }

    // MARK: - Quadrant names

    /// Sets one quadrant text. An empty text or a title in use shows an alert.
    func setQuadrantText(_ value: String, _ quadrant: Quadrant, _ text: QuadrantText) {
        settingsChange { try $0.setQuadrantText(value, quadrant, text) }
    }

    func resetQuadrantText(_ quadrant: Quadrant, _ text: QuadrantText? = nil) {
        settingsChange { try $0.resetQuadrantText(quadrant, text) }
    }

    /// A settings change is not on the window's undo stack: the user cannot see it there.
    private func settingsChange(_ body: (ItemRepository) throws -> Void) {
        let undo = context.undoManager
        context.undoManager = nil
        defer { context.undoManager = undo }
        do {
            try body(repo)
        } catch {
            message = AppMessage(title: "Cannot Change the Quadrant", text: error.localizedDescription)
        }
        refreshNames()
    }

    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            reload()
        }
    }

    private func startObserving() {
        signalObserver = StoreChangeObserver { [weak self] in
            MainActor.assumeIsolated { self?.scheduleReload() }
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, event.endDate != nil, event.succeeded else { return }
            MainActor.assumeIsolated { self?.scheduleReload() }
        })
        // An undo changes the context; save it, as every other change is saved at once.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.save() }
            })
        }
    }

    // MARK: - Reading

    func shortIDs() -> [UUID: String] { (try? repo.shortIDs()) ?? [:] }

    /// The open sub-items of `item` at every level.
    func openDescendants(of item: Item) -> [Item] {
        repo.descendants(of: item).filter { !$0.isCompleted }
    }
}
