import RemCore
import SwiftData
import SwiftUI

/// The main screen: the open items, and the items completed today, in the user's sort order.
/// In the Priority order, each quadrant is a section.
struct ItemListView: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @Query private var items: [Item]
    @AppStorage(ItemSort.key, store: .rem) private var sort: ItemSort = .fallback
    @State private var isAdding = false

    var body: some View {
        @Bindable var store = store
        let now = Date()
        let sections = sort.sections(ItemFilter.all.roots(items, sort: sort, now: now))

        NavigationStack(path: $store.path) {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.items) { item in
                            ItemNode(item: item, sort: sort, now: now)
                        }
                    } header: {
                        if let quadrant = section.quadrant {
                            QuadrantHeader(quadrant: quadrant, openCount: section.items.count(where: { !$0.isCompleted }))
                        }
                    }
                }
            }
            .overlay {
                if sections.isEmpty {
                    ContentUnavailableView {
                        Label("No Items", systemImage: "checklist")
                    } description: {
                        Text("Tap New Item to add an item.")
                    }
                }
            }
            .navigationTitle("Rem")
            .navigationDestination(for: Item.self) { item in
                ItemDetailView(item: item)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker(selection: $sort) {
                            ForEach(ItemSort.allCases, id: \.self) { sort in
                                Text(sort.title).tag(sort)
                            }
                        } label: {
                            Label("Sort By", systemImage: "arrow.up.arrow.down")
                        }
                        .pickerStyle(.menu)
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        isAdding = true
                    } label: {
                        Label("New Item", systemImage: "plus.circle.fill")
                            .labelStyle(.titleAndIcon)
                            .fontWeight(.semibold)
                    }
                    Spacer()
                }
            }
            .sheet(isPresented: $isAdding) {
                NewItemSheet()
            }
        }
        .itemConfirmations()
        .alert(store.message?.title ?? "", isPresented: Binding(
            get: { store.message != nil }, set: { if !$0 { store.message = nil } }
        )) {
            Button("OK") { store.message = nil }
        } message: {
            Text(store.message?.text ?? "")
        }
        .onAppear { store.undoManager = undoManager }
        .onChange(of: undoManager) { _, manager in store.undoManager = manager }
    }
}

/// A section header: the quadrant title in its color, and the number of open items.
struct QuadrantHeader: View {
    @Environment(PhoneStore.self) private var store
    let quadrant: Quadrant
    let openCount: Int

    var body: some View {
        HStack {
            Text(store.names.title(quadrant))
                .font(.headline)
                .foregroundStyle(quadrant.color)
            Spacer()
            if openCount > 0 {
                Text("\(openCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(store.names.action(quadrant))
    }
}

/// A row and, under a disclosure triangle, its sub-items at every level.
struct ItemNode: View {
    let item: Item
    let sort: ItemSort
    let now: Date
    @State private var isExpanded = true

    var body: some View {
        let children = ItemFilter.all.children(of: item, sort: sort, now: now)
        if children.isEmpty {
            ItemRow(item: item, showsQuadrant: sort != .priority, now: now)
        } else {
            DisclosureGroup(isExpanded: $isExpanded) {
                ForEach(children) { child in
                    ItemNode(item: child, sort: sort, now: now)
                }
            } label: {
                ItemRow(item: item, showsQuadrant: sort != .priority, now: now)
            }
        }
    }
}

extension View {
    /// The questions before a change of an item with sub-items, and the priority sheet of the
    /// swipe action. Put on the root of the screen, so that a row and the detail view can ask.
    func itemConfirmations() -> some View {
        modifier(ItemConfirmations())
    }
}

private struct ItemConfirmations: ViewModifier {
    @Environment(PhoneStore.self) private var store

    func body(content: Content) -> some View {
        @Bindable var store = store
        content
            .confirmationDialog(
                "Complete the sub-items too?",
                isPresented: isSet($store.confirmComplete), titleVisibility: .visible,
                presenting: store.confirmComplete
            ) { item in
                Button("Complete All") { store.completeConfirmed() }
                Button("Cancel", role: .cancel) { store.confirmComplete = nil }
            } message: { item in
                Text("“\(item.title)” has \(subItems(store.openDescendantCount(of: item), open: true)).")
            }
            .confirmationDialog(
                "Delete the sub-items too?",
                isPresented: isSet($store.confirmDelete), titleVisibility: .visible,
                presenting: store.confirmDelete
            ) { item in
                Button("Delete All", role: .destructive) { store.deleteConfirmed() }
                Button("Cancel", role: .cancel) { store.confirmDelete = nil }
            } message: { item in
                Text("“\(item.title)” has \(subItems(store.descendantCount(of: item), open: false)).")
            }
            .confirmationDialog(
                "Priority", isPresented: isSet($store.prioritize), titleVisibility: .visible,
                presenting: store.prioritize
            ) { item in
                ForEach(Quadrant.allCases.filter { $0 != item.quadrant }, id: \.self) { quadrant in
                    Button("Move to \(store.names.title(quadrant))") { store.move(item, to: quadrant) }
                }
                if item.rank.stepped(up: true) != nil {
                    Button("Raise Rank") { store.stepRank(item, up: true) }
                }
                if item.rank.stepped(up: false) != nil {
                    Button("Lower Rank") { store.stepRank(item, up: false) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { item in
                Text("“\(item.title)” is in \(store.names.title(item.quadrant)), rank \(item.rank.title).")
            }
    }

    private func subItems(_ count: Int, open: Bool) -> String {
        let noun = count == 1 ? "sub-item" : "sub-items"
        return open ? "\(count) open \(noun)" : "\(count) \(noun)"
    }

    /// A Bool binding that is true while `value` has an item. Setting false clears it.
    private func isSet(_ value: Binding<Item?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
