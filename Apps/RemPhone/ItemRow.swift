import RemCore
import SwiftData
import SwiftUI

/// One row of the list: the complete button, the title, and a line with the rank, the due
/// date, the tags and the sub-item count. A tap opens the details. Swipe right to complete,
/// swipe left to delete or to change the priority, touch and hold for all the actions, and
/// touch, hold and drag to move the item (see `SectionRows`).
struct ItemRow: View {
    @Environment(PhoneStore.self) private var store
    let item: Item
    /// In the Priority order, the section header shows the quadrant; the row does not.
    let showsQuadrant: Bool
    let now: Date

    var body: some View {
        NavigationLink(value: item) {
            HStack(spacing: 12) {
                CompleteButton(item: item)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .strikethrough(item.isCompleted)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                    details
                }
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                store.toggleComplete(item)
            } label: {
                if item.isCompleted {
                    Label("Open", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Complete", systemImage: "checkmark")
                }
            }
            .tint(.green)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                store.requestDelete(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                store.prioritize = item
            } label: {
                Label("Priority", systemImage: "flag")
            }
            .tint(.orange)
        }
        .draggable(item.uuid.uuidString)
        .contextMenu {
            ItemMenu(item: item)
        }
    }

    /// The second line. Nothing shows for an item with no rank, due date, tags or sub-items.
    @ViewBuilder private var details: some View {
        let children = item.children ?? []
        let hasDetails = showsQuadrant || item.rank != .normal || item.dueDate != nil
            || !item.tagNames.isEmpty || !children.isEmpty
        if hasDetails {
            HStack(spacing: 8) {
                if showsQuadrant {
                    Text(store.names.title(item.quadrant))
                        .fontWeight(.semibold)
                        .foregroundStyle(item.quadrant.color)
                }
                if let symbol = item.rank.symbol {
                    // A symbol in the text: a Label puts a wide gap after its icon.
                    Text("\(Image(systemName: symbol)) \(item.rank.displayName)")
                }
                if let due = dueText {
                    Text(due)
                        .foregroundStyle(item.isOverdue(now: now) ? Color.red : Color.secondary)
                }
                if !item.tagNames.isEmpty {
                    Text(item.tagNames.map { "#\($0)" }.joined(separator: " "))
                        .foregroundStyle(.tint)
                }
                if !children.isEmpty {
                    Text("\(Image(systemName: "list.bullet.indent")) \(children.count(where: \.isCompleted))/\(children.count)")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    private var dueText: String? {
        guard let date = item.dueDate else { return nil }
        return item.dueHasTime
            ? date.formatted(date: .abbreviated, time: .shortened)
            : date.formatted(date: .abbreviated, time: .omitted)
    }
}

/// The circle at the start of a row. A tap completes the item, or opens it again.
struct CompleteButton: View {
    @Environment(PhoneStore.self) private var store
    let item: Item

    var body: some View {
        Button {
            store.toggleComplete(item)
        } label: {
            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(item.isCompleted ? item.quadrant.color : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
        }
        // Without this, a tap on the circle also opens the details.
        .buttonStyle(.borderless)
        .sensoryFeedback(.success, trigger: item.isCompleted) { _, done in done }
        .accessibilityLabel(item.isCompleted ? "Open \(item.title) again" : "Complete \(item.title)")
    }
}

/// The actions of the touch-and-hold menu of a row.
struct ItemMenu: View {
    @Environment(PhoneStore.self) private var store
    let item: Item

    var body: some View {
        Button {
            store.toggleComplete(item)
        } label: {
            if item.isCompleted {
                Label("Mark as Open", systemImage: "circle")
            } else {
                Label("Complete", systemImage: "checkmark.circle")
            }
        }
        Button {
            store.path.append(item)
        } label: {
            Label("Details", systemImage: "info.circle")
        }
        Picker(selection: Binding(get: { item.quadrant }, set: { store.move(item, to: $0) })) {
            ForEach(Quadrant.allCases, id: \.self) { quadrant in
                Text(store.names.title(quadrant)).tag(quadrant)
            }
        } label: {
            Label("Move To", systemImage: "square.grid.2x2")
        }
        .pickerStyle(.menu)
        Picker(selection: Binding(get: { item.rank }, set: { store.setRank(item, $0) })) {
            ForEach(Rank.allCases, id: \.self) { rank in
                Text(rank.displayName).tag(rank)
            }
        } label: {
            Label("Rank", systemImage: "arrow.up.arrow.down")
        }
        .pickerStyle(.menu)
        Divider()
        Button(role: .destructive) {
            store.requestDelete(item)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}
