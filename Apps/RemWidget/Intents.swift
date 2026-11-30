import AppIntents
import Foundation
import RemCore
import RemPrint
import WidgetKit

/// The checkbox of a widget row. The item is found by its `uuid`, not by its position,
/// because the list can change between the widget reload and the click.
struct CompleteItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete Item"
    static let isDiscoverable = false

    @Parameter(title: "Item ID")
    var itemID: String

    init() {}

    init(id: UUID) {
        itemID = id.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: itemID) else { throw RemError.notFound(itemID) }
        let repo = try WidgetStore.repository()
        // As the menu bar: the open sub-items are completed too.
        try repo.complete(try repo.item(withID: id), withChildren: true)
        StoreChangeSignal.post()
        return .result()
    }
}

/// The widget's print button: the same label as `rem print` and the app's Print Labels.
struct PrintLabelIntent: AppIntent {
    static let title: LocalizedStringResource = "Print Labels"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        do {
            let job = try WidgetStore.printJob(try WidgetStore.repository())
            let lines = try await LabelPrinter.send(job, to: PrinterSettings.resolve())
            PrintStatus.save("Printed \(lines) lines")
        } catch {
            PrintStatus.save("Print failed: \(error.localizedDescription)")
        }
        return .result()
    }
}
