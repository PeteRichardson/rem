import RemCore
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @State private var workspace: Workspace

    init(store: AppStore) {
        _workspace = State(initialValue: Workspace(store: store))
    }

    var body: some View {
        @Bindable var workspace = workspace
        @Bindable var store = store
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: Layout.sidebarMin, ideal: 210)
        } detail: {
            OutlineView()
                .frame(minWidth: Layout.outlineMin)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { workspace.outlineWidth = $0 }
        }
        .inspector(isPresented: $workspace.showInspector) {
            InspectorView()
                .inspectorColumnWidth(min: Layout.inspectorMin, ideal: Layout.inspectorIdeal, max: 420)
        }
        .toolbar {
            ToolbarItemGroup {
                Button("New Item", systemImage: "plus") { workspace.newItem(asChild: false) }
                    .help("New item after the selected item (⌘N)")
                Button("New Sub-item", systemImage: "text.badge.plus") { workspace.newItem(asChild: true) }
                    .help("New sub-item of the selected item (⇧⌘N)")
                    .disabled(workspace.selectedItem == nil)
                Button("Print", systemImage: "printer") { workspace.printView() }
                    .help("Print all the items in this view on the label printer (⌘P). "
                          + "Control-click to print only the selected items.")
                    .contextMenu {
                        Button("Print Selected Labels") { workspace.printSelection() }
                            .disabled(workspace.selection.isEmpty)
                    }
                SortMenu(workspace: workspace)
                Button("Inspector", systemImage: "sidebar.right") { workspace.toggleInspector() }
                    .help("Show or hide the inspector (⌥⌘I)")
            }
        }
        .background(WindowReader { workspace.window = $0 })
        .environment(workspace)
        .focusedSceneValue(workspace)
        .onAppear { store.undoManager = undoManager }
        .onOpenURL { url in
            if let link = RemLink(url: url) { workspace.open(link) }
        }
        .onChange(of: undoManager) { _, manager in store.undoManager = manager }
        .confirmationDialog(confirmTitle, isPresented: Binding(
            get: { workspace.confirmComplete != nil },
            set: { if !$0 { workspace.confirmComplete = nil } })) {
            Button("Complete All") { workspace.completeConfirmed() }
            Button("Cancel", role: .cancel) { workspace.confirmComplete = nil }
        } message: {
            Text("The sub-items are completed too.")
        }
        .alert(store.message?.title ?? "", isPresented: Binding(
            get: { store.message != nil },
            set: { if !$0 { store.message = nil } })) {
            Button("OK") { store.message = nil }
        } message: {
            Text(store.message?.text ?? "")
        }
    }

    private var confirmTitle: String {
        guard let item = workspace.confirmComplete else { return "" }
        let count = store.openDescendants(of: item).count
        return "“\(item.title)” has \(count) open sub-item(s). Complete them all?"
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @Environment(AppStore.self) private var store
    @Environment(Workspace.self) private var workspace
    @Query private var items: [Item]
    @Query(sort: \Tag.name) private var tags: [Tag]

    var body: some View {
        @Bindable var workspace = workspace
        List(selection: $workspace.filter) {
            Section("Items") {
                row(.all, "tray.full")
                row(.today, "calendar")
                row(.done, "checkmark.circle", badge: false)
            }
            Section("Quadrants") {
                ForEach(Quadrant.allCases, id: \.self) { quadrant in
                    // Drop items here to move them to the quadrant.
                    row(.quadrant(quadrant), quadrant.symbol)
                        .dropDestination(for: String.self) { ids, _ in workspace.drop(ids, on: quadrant) }
                }
            }
            if !tags.isEmpty {
                Section("Tags") {
                    ForEach(tags.map(\.name).uniqued(), id: \.self) { name in
                        row(.tag(name), "number")
                    }
                }
            }
        }
    }

    private func row(_ filter: ItemFilter, _ symbol: String, badge: Bool = true) -> some View {
        let open = badge ? filter.roots(items).filter { !$0.isCompleted }.count : 0
        return Label(filter.title(store.names), systemImage: symbol)
            .badge(open)
            .tag(filter)
    }
}

// MARK: - Outline

struct OutlineView: View {
    @Environment(AppStore.self) private var store
    @Environment(Workspace.self) private var workspace
    @Query private var items: [Item]

    var body: some View {
        @Bindable var workspace = workspace
        let filter = workspace.currentFilter
        let now = Date()
        let sections = filter.sections(items, sort: workspace.sort, now: now)
        let ids = store.shortIDs()
        let context = OutlineContext(filter: filter, sort: workspace.sort, now: now, ids: ids)
        Group {
            if sections.allSatisfy(\.items.isEmpty) {
                ContentUnavailableView {
                    Label("No Items", systemImage: "checklist")
                } description: {
                    Text(filter == .done ? "Completed items show here." : "Press ⌘N to add an item.")
                }
            } else {
                List(selection: $workspace.selection) {
                    ForEach(sections) { section in
                        Section {
                            OutlineSection(section: section, context: context)
                        } header: {
                            OutlineSectionHeader(section: section)
                        }
                    }
                }
                // The selection, or only the row of the click when that row is not selected.
                .contextMenu(forSelectionType: UUID.self) { ids in
                    PriorityCommands(workspace: workspace, ids: ids)
                }
                .onDeleteCommand { workspace.deleteSelection() }
                .onKeyPress(.tab, phases: .down) { press in
                    if press.modifiers.contains(.shift) { workspace.outdent() } else { workspace.indent() }
                    return .handled
                }
            }
        }
        .navigationTitle(filter.title(store.names))
        .navigationSubtitle(filter.subtitle(store.names))
    }
}

/// Values that every row of one outline uses.
struct OutlineContext {
    var filter: ItemFilter
    var sort: ItemSort
    var now: Date
    var ids: [UUID: String]
}

/// The top-level rows of one section. In a quadrant section, a drop between rows moves the
/// items to that place and changes their priority; an empty quadrant section has a row to
/// drop on. The other sections take no drop between rows: their order does not change.
struct OutlineSection: View {
    @Environment(Workspace.self) private var workspace
    let section: ItemSection
    let context: OutlineContext

    var body: some View {
        if section.quadrant != nil {
            if section.items.isEmpty {
                Text("Drag items here")
                    .foregroundStyle(.tertiary)
                    .dropDestination(for: String.self) { ids, _ in workspace.drop(ids, at: 0, in: section) }
            } else {
                rows.dropDestination(for: String.self) { ids, offset in
                    workspace.drop(ids, at: offset, in: section)
                }
            }
        } else {
            rows
        }
    }

    private var rows: some DynamicViewContent {
        ForEach(section.items, id: \.uuid) { item in
            OutlineNode(item: item, context: context)
        }
    }
}

/// A section header: the quadrant title in its color, or "Completed", and the number of rows.
/// An age order shows all the open rows in one section with no title.
struct OutlineSectionHeader: View {
    @Environment(AppStore.self) private var store
    let section: ItemSection

    var body: some View {
        switch section.kind {
        case .quadrant(let quadrant):
            HStack {
                Text(store.names.title(quadrant)).foregroundStyle(quadrant.color)
                Spacer()
                Text("\(section.items.count)").foregroundStyle(.secondary)
            }
            .help(store.names.action(quadrant))
        case .all:
            EmptyView()
        case .completed:
            Text("Completed")
        }
    }
}

/// The sub-items of one item. A drop between rows moves items to that place.
struct OutlineLevel: View {
    @Environment(Workspace.self) private var workspace
    let items: [Item]
    let parent: Item
    let context: OutlineContext

    var body: some View {
        ForEach(items, id: \.uuid) { item in
            OutlineNode(item: item, context: context)
        }
        .dropDestination(for: String.self) { ids, offset in
            workspace.drop(ids, at: offset, among: items, of: parent)
        }
    }
}

/// One item, and its sub-items in a disclosure group.
struct OutlineNode: View {
    @Environment(Workspace.self) private var workspace
    let item: Item
    let context: OutlineContext

    var body: some View {
        let children = context.filter.children(of: item, now: context.now)
        if children.isEmpty {
            row
        } else {
            DisclosureGroup(isExpanded: Binding(
                get: { !workspace.collapsed.contains(item.uuid) },
                set: { open in
                    if open { workspace.collapsed.remove(item.uuid) } else { workspace.collapsed.insert(item.uuid) }
                })) {
                OutlineLevel(items: children, parent: item, context: context)
            } label: {
                row
            }
        }
    }

    private var row: some View {
        ItemRow(item: item, shortID: context.ids[item.uuid] ?? item.hexID, now: context.now)
            .tag(item.uuid)
            .draggable(item.uuid.uuidString)
            .dropDestination(for: String.self) { ids, _ in workspace.drop(ids, onto: item) }
    }
}

// MARK: - Sort

/// The toolbar control that shows the order of the outline in text, for example
/// "Sort: Priority". A click shows the same choices as View ▸ Sort By. Done always shows
/// the newest completed items first, so there the control only shows that.
struct SortMenu: View {
    @Bindable var workspace: Workspace

    var body: some View {
        let usesSort = workspace.currentFilter.usesSort
        Menu {
            SortPicker(workspace: workspace)
        } label: {
            Text("Sort: \(usesSort ? workspace.sort.title : "Completion Date")")
        }
        .fixedSize()
        .disabled(!usesSort)
        .help("The order of the items. Press ⌃⌘S for the next order.")
    }
}

/// One choice for each order, with a check mark on the current order.
struct SortPicker: View {
    @Bindable var workspace: Workspace

    var body: some View {
        Picker("Sort By", selection: $workspace.sort) {
            ForEach(ItemSort.allCases, id: \.self) { sort in
                Text(sort.title).tag(sort)
            }
        }
        .pickerStyle(.inline)
    }
}

// MARK: - Helpers

/// Gives the window that holds this view.
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView { Reader(found: found) }
    func updateNSView(_ view: NSView, context: Context) {}

    final class Reader: NSView {
        let found: (NSWindow) -> Void
        init(found: @escaping (NSWindow) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { found(window) }
        }
    }
}

extension ItemFilter {
    func subtitle(_ names: QuadrantNames) -> String {
        switch self {
        case .quadrant(let quadrant): names.action(quadrant)
        case .today: "Due today or before"
        default: ""
        }
    }
}

extension Quadrant {
    var symbol: String {
        switch self {
        case .doFirst: "exclamationmark.circle"
        case .plan: "calendar.badge.clock"
        case .delegate: "person.2"
        case .eliminate: "trash"
        }
    }
}

extension Array where Element: Hashable {
    /// The elements in order, with each value once.
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

/// Column widths. The window is never narrower than the three minimums together.
enum Layout {
    static let sidebarMin: CGFloat = 180
    static let outlineMin: CGFloat = 220
    static let inspectorMin: CGFloat = 260
    static let inspectorIdeal: CGFloat = 300
    static let windowMin = sidebarMin + outlineMin + inspectorMin
}
