import Foundation
import RemCore
import RemPrint
import SwiftData

/// The widget's access to the shared store. As the CLI, it opens the store file with no
/// CloudKit. After a change it posts `StoreChangeSignal`: the open Mac app then reloads and
/// sends the change to iCloud. When the Mac app is not open, the change stays on this Mac
/// until the app opens.
enum WidgetStore {
    static func repository() throws -> ItemRepository {
        ItemRepository(container: try RemStore.makeContainer(.forCLI()))
    }

    /// The same job as `rem print` with no options: the open items of the grid.
    static func printJob(_ repo: ItemRepository) throws -> PrintJob {
        try PrintJob.view(.all, repo: repo, names: repo.quadrantNames())
    }
}

/// The result of the last print from the widget, in the App Group defaults, so that the
/// widget can show it for a short time.
struct PrintStatus {
    static let showFor: TimeInterval = 60
    private static let textKey = "widgetPrintStatus"
    private static let dateKey = "widgetPrintDate"

    var text: String
    var date: Date

    var expires: Date { date.addingTimeInterval(Self.showFor) }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: StoreLocation.defaultAppGroup) }

    static func save(_ text: String) {
        defaults?.set(text, forKey: textKey)
        defaults?.set(Date.now, forKey: dateKey)
    }

    /// The status, when it is not older than `showFor`.
    static func current(at now: Date) -> PrintStatus? {
        guard let text = defaults?.string(forKey: textKey),
              let date = defaults?.object(forKey: dateKey) as? Date else { return nil }
        let status = PrintStatus(text: text, date: date)
        return status.expires > now ? status : nil
    }
}
