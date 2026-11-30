import AppIntents
import Foundation
import RemCore
import RemPrint
import WidgetKit

// The buttons of the widgets. Items are found by their `uuid`, not by their position,
// because the list can change between the widget reload and the click. WidgetKit reloads
// the widgets after each intent.

/// The checkbox of a widget row.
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

/// The print button: the same label as `rem print` and the app's Print Labels.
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

/// Select and Done in the title bar. Done clears the selection.
struct SelectModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Select Items"
    static let isDiscoverable = false

    @Parameter(title: "On")
    var isOn: Bool

    init() {}

    init(_ isOn: Bool) {
        self.isOn = isOn
    }

    func perform() async throws -> some IntentResult {
        WidgetSelection(isSelecting: isOn).save()
        return .result()
    }
}

/// A click on an item in select mode.
struct ToggleSelectedIntent: AppIntent {
    static let title: LocalizedStringResource = "Select Item"
    static let isDiscoverable = false

    @Parameter(title: "Item ID")
    var itemID: String

    init() {}

    init(id: UUID) {
        itemID = id.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: itemID) else { throw RemError.notFound(itemID) }
        var selection = WidgetSelection.current
        if selection.ids.remove(id) == nil { selection.ids.insert(id) }
        selection.save()
        return .result()
    }
}

/// A click on a section heading in select mode: the selected items move to that quadrant.
struct MoveToQuadrantIntent: AppIntent {
    static let title: LocalizedStringResource = "Move Selected Items"
    static let isDiscoverable = false

    @Parameter(title: "Quadrant")
    var quadrant: String

    init() {}

    init(_ quadrant: Quadrant) {
        self.quadrant = quadrant.rawValue
    }

    func perform() async throws -> some IntentResult {
        guard let target = Quadrant(rawValue: quadrant) else { throw RemError.invalidArgument(quadrant) }
        try WidgetStore.changeSelection { try $0.moveToQuadrant($1, target) }
        return .result()
    }
}

/// The up and down buttons in select mode: one place in the order that the widget shows.
struct MoveInQuadrantIntent: AppIntent {
    static let title: LocalizedStringResource = "Move Selected Items Up or Down"
    static let isDiscoverable = false

    @Parameter(title: "Up")
    var up: Bool

    init() {}

    init(up: Bool) {
        self.up = up
    }

    func perform() async throws -> some IntentResult {
        try WidgetStore.changeSelection { try $0.moveInQuadrant($1, up: up) }
        return .result()
    }
}

/// The rank buttons in select mode.
struct SetRankIntent: AppIntent {
    static let title: LocalizedStringResource = "Set the Rank of Selected Items"
    static let isDiscoverable = false

    @Parameter(title: "Rank")
    var rank: Int

    init() {}

    init(_ rank: Rank) {
        self.rank = rank.rawValue
    }

    func perform() async throws -> some IntentResult {
        guard let value = Rank(rawValue: rank) else { throw RemError.invalidArgument("\(rank)") }
        try WidgetStore.changeSelection { try $0.setRank($1, value) }
        return .result()
    }
}
