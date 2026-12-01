import RemCore
import SwiftData
import SwiftUI

@main
struct RemPhoneApp: App {
    @State private var store = PhoneStore()

    var body: some Scene {
        WindowGroup {
            ItemListView()
                .environment(store)
        }
        .modelContainer(store.container)
    }
}

extension UserDefaults {
    /// The App Group defaults: settings of this device that are not synced (the sort order).
    static var rem: UserDefaults {
        UserDefaults(suiteName: RemIdentifiers.iOSAppGroup) ?? .standard
    }
}

extension Quadrant {
    /// The same colors as the Mac app.
    var color: Color {
        switch self {
        case .doFirst: .red
        case .plan: .blue
        case .delegate: .orange
        case .eliminate: .gray
        }
    }
}

extension Rank {
    /// The name in a picker.
    var displayName: String { title.capitalized }

    /// An arrow for a high or a low rank. The normal rank has no symbol.
    var symbol: String? {
        switch self {
        case .high: "arrow.up"
        case .normal: nil
        case .low: "arrow.down"
        }
    }
}
