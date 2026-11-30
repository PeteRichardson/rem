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

/// The Item menu, and New Item / Print in the File menu.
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
                .disabled(one)
            Button("Move Down") { workspace?.moveDown() }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(one)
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
