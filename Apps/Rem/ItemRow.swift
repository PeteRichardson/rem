import RemCore
import SwiftData
import SwiftUI

/// One outline row: checkbox, short ID, title (edited in place), sub-item count, tags,
/// due date and quadrant.
struct ItemRow: View {
    @Environment(AppStore.self) private var store
    @Environment(Workspace.self) private var workspace
    let item: Item
    let shortID: String
    let now: Date

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Button {
                workspace.toggleComplete(item)
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.isCompleted ? Color.green : Color.secondary)
                    .imageScale(.large)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isCompleted ? "Open \(item.title) again" : "Complete \(item.title)")
            .help(item.isCompleted ? "Open the item again" : "Complete the item")

            Text(shortID)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)

            // A TextField ignores .strikethrough, so a completed title is plain text.
            // Rename a completed item in the inspector.
            if item.isCompleted {
                Text(item.title)
                    .strikethrough()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Title", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { commit(andContinue: true) }
            }

            if let count = childCount {
                Text(count).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(item.tagNames, id: \.self) { name in
                Text("#\(name)")
                    .font(.caption)
                    .padding(.horizontal, 5)
                    .background(.tint.opacity(0.15), in: Capsule())
            }
            if let due = dueText {
                Text(due)
                    .font(.caption)
                    .foregroundStyle(item.isOverdue(now: now) ? Color.red : Color.secondary)
            }
            QuadrantBadge(item: item)
        }
        .onAppear {
            draft = item.title
            if workspace.focusedTitle == item.uuid { focused = true }
        }
        .onChange(of: item.title) { _, title in
            if !focused { draft = title }
        }
        .onChange(of: workspace.focusedTitle) { _, id in
            if id == item.uuid { focused = true }
        }
        .onChange(of: focused) { _, isFocused in
            if isFocused {
                workspace.focusedTitle = item.uuid
            } else {
                commit(andContinue: false)
            }
        }
    }

    /// Saves the title. Return on a new item makes the next item (as in an outliner).
    private func commit(andContinue: Bool) {
        guard item.modelContext != nil, !item.isDeleted else { return }
        if workspace.focusedTitle == item.uuid { workspace.focusedTitle = nil }
        let isNew = workspace.newItemID == item.uuid
        // "Buy cereal #Groceries": the title "Buy cereal" and the tag `groceries`.
        let (title, tags) = TitleParser.split(draft)
        if title.isEmpty {
            if isNew {
                workspace.newItemID = nil
                store.perform("Delete Item") { try $0.delete(item) }
            } else {
                draft = item.title
            }
            return
        }
        if item.isChanged(byTitle: title, tags: tags) {
            store.perform("Rename Item") { try $0.edit(item, title: title, addingTags: tags) }
        }
        draft = item.title
        if andContinue && isNew {
            workspace.newItem(asChild: false)
        } else if isNew {
            workspace.newItemID = nil
        }
    }

    /// "1/3" = 1 of 3 sub-items done.
    private var childCount: String? {
        let children = item.children ?? []
        guard !children.isEmpty else { return nil }
        return "\(children.filter(\.isCompleted).count)/\(children.count)"
    }

    private var dueText: String? {
        guard let date = item.dueDate else { return nil }
        return item.dueHasTime
            ? date.formatted(date: .abbreviated, time: .shortened)
            : date.formatted(date: .abbreviated, time: .omitted)
    }
}

/// The quadrant title and the `t` digit, in the quadrant color.
struct QuadrantBadge: View {
    @Environment(AppStore.self) private var store
    let item: Item

    var body: some View {
        let color = item.quadrant.color
        Text("\(store.names.title(item.quadrant)) \(item.tPriority.rawValue)")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
            .help("\(store.names.heading(item.quadrant)), \(item.tPriority.name)")
    }
}

extension Quadrant {
    var color: Color {
        switch self {
        case .doFirst: .red
        case .plan: .blue
        case .delegate: .orange
        case .eliminate: .gray
        }
    }
}
