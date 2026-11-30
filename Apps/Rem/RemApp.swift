import RemCore
import SwiftData
import SwiftUI
import os

@main
struct RemApp: App {
    static let mainWindow = "main"
    @State private var store = AppStore()

    init() {
        Logger(subsystem: "com.peterichardson.rem", category: "app")
            .notice("Rem started from build \(BuildStamp.main.description, privacy: .public)")
        LoginItem.registerOnFirstLaunch()
        Notifier.shared.start()
    }

    var body: some Scene {
        Window("Rem", id: Self.mainWindow) {
            ContentView(store: store)
                .frame(minHeight: 400)
        }
        .environment(store)
        .modelContext(store.context)
        .commands { RemCommands() }

        MenuBarExtra("Rem", systemImage: "checklist") {
            MenuBarView()
                .environment(store)
                .modelContext(store.context)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(store)
        }
    }
}

/// The Item menu, New Item / Print in the File menu, and Sort By in the View menu.
struct RemCommands: Commands {
    @FocusedValue(Workspace.self) private var workspace

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Item") { workspace?.newItem(asChild: false) }
                .keyboardShortcut("n")
                .disabled(workspace == nil)
            Button("New Sub-item") { workspace?.newItem(asChild: true) }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(workspace?.selectedItem == nil)
        }
        CommandGroup(replacing: .printItem) {
            Button("Print Labels") { workspace?.printView() }
                .keyboardShortcut("p")
                .disabled(workspace == nil)
            Button("Print Selected Labels") { workspace?.printSelection() }
                .keyboardShortcut("p", modifiers: [.command, .control])
                .disabled(workspace?.selection.isEmpty ?? true)
        }
        CommandGroup(after: .toolbar) {
            Menu("Sort By") {
                if let workspace {
                    SortPicker(workspace: workspace)
                    Divider()
                    Button("Next Sort Order") { workspace.cycleSort() }
                        .keyboardShortcut("s", modifiers: [.command, .control])
                }
            }
            .disabled(workspace == nil)
            Divider()
        }
        CommandMenu("Item") {
            let one = workspace?.selectedItem == nil
            let none = workspace?.selection.isEmpty ?? true
            Button("Complete") { workspace?.toggleCompleteSelection() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(none)
            Divider()
            Button("Indent") { workspace?.indent() }
                .keyboardShortcut("]")
                .disabled(one)
            Button("Outdent") { workspace?.outdent() }
                .keyboardShortcut("[")
                .disabled(one)
            Button("Move Up") { workspace?.moveUp() }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                .disabled(!(workspace?.canMoveUp ?? false))
            Button("Move Down") { workspace?.moveDown() }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(!(workspace?.canMoveDown ?? false))
            Divider()
            PriorityCommands(workspace: workspace, ids: workspace?.selection ?? [])
            Divider()
            Button("Delete") { workspace?.deleteSelection() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(none)
            Divider()
            Button("Show Inspector") { workspace?.toggleInspector() }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(workspace == nil)
        }
    }
}

/// Move to a quadrant and change the rank of items: the selection in the Item menu (with
/// keys), and the rows of a right-click in the context menu.
struct PriorityCommands: View {
    let workspace: Workspace?
    let ids: Set<UUID>

    var body: some View {
        Group {
            Menu("Move To") {
                ForEach(Array(Quadrant.allCases.enumerated()), id: \.element) { index, quadrant in
                    Button(workspace?.store.names.title(quadrant) ?? quadrant.defaultTitle) {
                        workspace?.move(ids, to: quadrant)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
            Button("Raise Rank") { workspace?.changeRank(ids, up: true) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .control])
            Button("Lower Rank") { workspace?.changeRank(ids, up: false) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .control])
        }
        .disabled(ids.isEmpty)
    }
}
