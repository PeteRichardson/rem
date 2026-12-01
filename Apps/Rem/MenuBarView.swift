import RemCore
import SwiftData
import SwiftUI

/// The menu bar window: quick add, and the open DO items.
struct MenuBarView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Query private var items: [Item]
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let doItems = ItemFilter.quadrant(.doFirst).roots(items).filter { !$0.isCompleted }
        VStack(alignment: .leading, spacing: 8) {
            TextField("Add an item: ui Call the bank #home", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(add)

            Text(store.names.title(.doFirst)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if doItems.isEmpty {
                Text("Nothing urgent and important.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(doItems, id: \.uuid) { item in
                            Button {
                                store.perform("Complete Item") { try $0.complete(item, withChildren: true) }
                            } label: {
                                Label(item.title, systemImage: "circle")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Complete the item")
                        }
                    }
                }
                .frame(maxHeight: 260)
            }

            Divider()
            HStack {
                Button("Open Rem") {
                    openWindow(id: RemApp.mainWindow)
                    NSApp.activate()
                }
                SettingsLink { Text("Settings…") }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 320)
        .onAppear { focused = true }
    }

    private func add() {
        let values = NewItem(quickEntry: text, names: store.names)
        guard !values.title.isEmpty else { return }
        if store.perform("Add Item", { try $0.add(values, parent: nil) }) != nil { text = "" }
    }
}
