import RemCore
import SwiftData
import SwiftUI

/// The main screen: the open items, and the items completed today, in the user's sort order.
/// In the Priority order, each quadrant is a section, also when it is empty. The completed
/// top-level items are in a Completed section at the end.
struct ItemListView: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @Query private var items: [Item]
    @AppStorage(ItemSort.key, store: .rem) private var sort: ItemSort = .fallback
    @State private var isAdding = false

    var body: some View {
        @Bindable var store = store
        let now = Date()
        let sections = ItemFilter.all.sections(items, sort: sort, now: now)
        // With no rows, the screen shows only "No Items", not four empty sections.
        let isEmpty = sections.allSatisfy(\.items.isEmpty)

        NavigationStack(path: $store.path) {
            List {
                ForEach(isEmpty ? [] : sections) { section in
                    Section {
                        SectionRows(section: section, now: now)
                    } header: {
                        SectionHeader(section: section)
                    }
                }
            }
            .overlay {
                if isEmpty {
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

/// The top-level rows of one section. Touch and hold a row, then drag it to a place in a
/// quadrant section: the item moves there and gets the priority of that place. An empty
/// quadrant section has a row to drop on. The other sections take no drop.
struct SectionRows: View {
    @Environment(PhoneStore.self) private var store
    let section: ItemSection
    let now: Date

    var body: some View {
        if section.quadrant != nil {
            if section.items.isEmpty {
                Text("Drag items here")
                    .foregroundStyle(.tertiary)
                    .dropDestination(for: String.self) { ids, _ in store.drop(ids, at: 0, in: section) }
            } else {
                rows.dropDestination(for: String.self) { ids, offset in
                    store.drop(ids, at: offset, in: section)
                }
            }
        } else {
            rows
        }
    }

    private var rows: some DynamicViewContent {
        ForEach(section.items) { item in
            ItemNode(item: item, showsQuadrant: section.quadrant == nil, now: now)
        }
    }
}

/// A section header: the quadrant title in its color and the number of rows, or "Completed".
/// An age order shows all the open rows in one section with no title.
struct SectionHeader: View {
    @Environment(PhoneStore.self) private var store
    let section: ItemSection

    var body: some View {
        switch section.kind {
        case .quadrant(let quadrant):
            HStack {
                Text(store.names.title(quadrant))
                    .font(.headline)
                    .foregroundStyle(quadrant.color)
                Spacer()
                if !section.items.isEmpty {
                    Text("\(section.items.count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .textCase(nil)
            .accessibilityElement(children: .combine)
            .accessibilityHint(store.names.action(quadrant))
        case .all:
            EmptyView()
        case .completed:
            Text("Completed")
                .font(.headline)
                .textCase(nil)
        }
    }
}

/// A row and, under a disclosure triangle, its sub-items at every level. Each row can be
/// dragged; a drop between sub-items moves items to that place.
struct ItemNode: View {
    @Environment(PhoneStore.self) private var store
    let item: Item
    /// In a quadrant section, the header shows the quadrant; the rows do not.
    let showsQuadrant: Bool
    let now: Date
    @State private var isExpanded = true

    var body: some View {
        let children = ItemFilter.all.children(of: item, now: now)
        if children.isEmpty {
            row
        } else {
            DisclosureGroup(isExpanded: $isExpanded) {
                ForEach(children) { child in
                    ItemNode(item: child, showsQuadrant: showsQuadrant, now: now)
                }
                .dropDestination(for: String.self) { ids, offset in
                    store.drop(ids, at: offset, among: children, of: item)
                }
            } label: {
                row
            }
        }
    }

    private var row: some View {
        ItemRow(item: item, showsQuadrant: showsQuadrant, now: now)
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
