import Foundation
import RemCore
import RemPrint
import SwiftData

/// The widgets' access to the shared store. As the CLI, they open the store file with no
/// CloudKit. After a change they post `StoreChangeSignal`: the open Mac app then reloads and
/// sends the change to iCloud. When the Mac app is not open, the change stays on this Mac
/// until the app opens.
enum WidgetStore {
    static func repository() throws -> ItemRepository {
        ItemRepository(container: try RemStore.makeContainer(.forCLI()))
    }

    /// The same job as `rem print` with no options: the open items of the grid.
    static func printJob(_ repo: ItemRepository, names: QuadrantNames? = nil) throws -> PrintJob {
        try PrintJob.view(.all, repo: repo, names: names ?? repo.quadrantNames())
    }

    /// Runs a change on the selected items that still exist, then tells the app.
    static func changeSelection(_ body: (ItemRepository, [Item]) throws -> Void) throws {
        let repo = try repository()
        let items = try repo.items(withIDs: WidgetSelection.current.ids)
        guard !items.isEmpty else { return }
        try body(repo, items)
        StoreChangeSignal.post()
    }

    static var defaults: UserDefaults? { UserDefaults(suiteName: StoreLocation.defaultAppGroup) }
}

/// The select mode of the widgets, in the App Group defaults. In select mode, a click on an
/// item selects it, and the title bar and the section headings act on the selected items.
/// Both widgets share it.
struct WidgetSelection {
    private static let selectingKey = "widgetSelecting"
    private static let idsKey = "widgetSelection"

    var isSelecting = false
    var ids: Set<UUID> = []

    static var current: WidgetSelection {
        let defaults = WidgetStore.defaults
        let ids = (defaults?.stringArray(forKey: idsKey) ?? []).compactMap(UUID.init(uuidString:))
        return WidgetSelection(isSelecting: defaults?.bool(forKey: selectingKey) ?? false, ids: Set(ids))
    }

    func save() {
        WidgetStore.defaults?.set(isSelecting, forKey: Self.selectingKey)
        WidgetStore.defaults?.set(ids.map(\.uuidString), forKey: Self.idsKey)
    }

    /// Only the items that the widget still shows stay selected.
    func keeping(_ shown: Set<UUID>) -> WidgetSelection {
        WidgetSelection(isSelecting: isSelecting, ids: ids.intersection(shown))
    }
}

/// The result of the last print from a widget, in the App Group defaults, so that the
/// widgets can show it for a short time.
struct PrintStatus {
    static let showFor: TimeInterval = 60
    private static let textKey = "widgetPrintStatus"
    private static let dateKey = "widgetPrintDate"

    var text: String
    var date: Date

    var expires: Date { date.addingTimeInterval(Self.showFor) }

    static func save(_ text: String) {
        WidgetStore.defaults?.set(text, forKey: textKey)
        WidgetStore.defaults?.set(Date.now, forKey: dateKey)
    }

    /// The status, when it is not older than `showFor`.
    static func current(at now: Date) -> PrintStatus? {
        guard let text = WidgetStore.defaults?.string(forKey: textKey),
              let date = WidgetStore.defaults?.object(forKey: dateKey) as? Date else { return nil }
        let status = PrintStatus(text: text, date: date)
        return status.expires > now ? status : nil
    }
}
