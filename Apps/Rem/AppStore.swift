import CoreData
import Foundation
import Observation
import RemCore
import SwiftData
import WidgetKit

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
///
/// The desktop widget reads the same store. The app reloads the widget after each save and
/// each reload, so that changes from the app, the CLI and CloudKit show there.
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
    /// How the inspector opens in a new window. Read again on each reload, as `names` is.
    private(set) var inspectorStart = InspectorStart.shown
    /// No view shows this, so a change does not need to redraw anything.
    @ObservationIgnored private var inspectorLastShown = true

    /// The window's undo manager. The context records its changes there.
    var undoManager: UndoManager? {
        didSet { context.undoManager = undoManager }
    }

    /// The context before the last reload. Views can still hold its items for a moment.
    @ObservationIgnored private var previousContext: ModelContext?
    @ObservationIgnored private var signalObserver: StoreChangeObserver?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private var widgetTask: Task<Void, Never>?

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
        refreshSettings()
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
        refreshSettings()
        reloadWidgets()
    }

    /// One widget reload for a group of saves (for example a move, which saves each row).
    private func reloadWidgets() {
        debounce(&widgetTask, milliseconds: 300) { WidgetCenter.shared.reloadAllTimelines() }
    }

    private func refreshSettings() {
        // Set only on a change: each reload would otherwise redraw every view that shows a name.
        let new = (try? repo.quadrantNames()) ?? QuadrantNames()
        if new != names { names = new }
        let start = (try? repo.inspectorStart()) ?? .shown
        if start != inspectorStart { inspectorStart = start }
        inspectorLastShown = (try? repo.inspectorLastShown()) ?? true
    }

    // MARK: - Quadrant names

    /// Sets one quadrant text. An empty text or a title in use shows an alert.
    func setQuadrantText(_ value: String, _ quadrant: Quadrant, _ text: QuadrantText) {
        settingsChange { try $0.setQuadrantText(value, quadrant, text) }
    }

    func resetQuadrantText(_ quadrant: Quadrant, _ text: QuadrantText? = nil) {
        settingsChange { try $0.resetQuadrantText(quadrant, text) }
    }

    // MARK: - Inspector

    func setInspectorStart(_ start: InspectorStart) {
        settingsChange("Cannot Change the Setting") { try $0.setInspectorStart(start) }
    }

    /// `true` when a new window opens with the inspector shown. From the cached values: a
    /// window can be made on each reload (`ContentView.init`), so this does not read the store.
    var inspectorShownInNewWindow: Bool {
        inspectorStart.shownInNewWindow(lastShown: inspectorLastShown)
    }

    /// Records the inspector state after the user shows or hides it. The user did not ask for
    /// this write, so a failure shows no alert: the next window then uses the old state.
    func recordInspector(shown: Bool) {
        inspectorLastShown = shown
        withoutUndo { try? repo.recordInspector(shown: shown) }
    }

    /// A settings change shows an alert on an error, and is not on the window's undo stack.
    private func settingsChange(_ errorTitle: String = "Cannot Change the Quadrant",
                                _ body: (ItemRepository) throws -> Void) {
        withoutUndo {
            do {
                try body(repo)
            } catch {
                message = AppMessage(title: errorTitle, text: error.localizedDescription)
            }
        }
        refreshSettings()
    }

    /// The user cannot see a settings change on the undo stack, so it is not put there.
    private func withoutUndo(_ body: () -> Void) {
        let undo = context.undoManager
        context.undoManager = nil
        defer { context.undoManager = undo }
        body()
    }

    private func scheduleReload() {
        debounce(&reloadTask, milliseconds: 200) { [weak self] in self?.reload() }
    }

    /// Runs `action` after `milliseconds`, unless a new call comes first.
    private func debounce(_ task: inout Task<Void, Never>?, milliseconds: Int, _ action: @escaping () -> Void) {
        task?.cancel()
        task = Task {
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            action()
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
        observers.append(center.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadWidgets() }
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
