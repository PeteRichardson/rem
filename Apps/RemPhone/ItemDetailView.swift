import RemCore
import SwiftData
import SwiftUI

/// The details of one item: title, notes, priority, due date and tags. Each change is saved
/// at once; a text field saves when it loses the focus or when the screen closes.
struct ItemDetailView: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: Item

    @State private var title = ""
    @State private var notes = ""
    @State private var confirmingDelete = false
    @FocusState private var focus: Field?

    private enum Field { case title, notes }

    var body: some View {
        // Another device can delete the item while this screen shows it.
        if item.modelContext == nil || item.isDeleted {
            ContentUnavailableView("Item Deleted", systemImage: "trash")
        } else {
            form
        }
    }

    private var form: some View {
        Form {
            Section {
                TextField("Title", text: $title)
                    .font(.headline)
                    .focused($focus, equals: .title)
                    .submitLabel(.done)
                    .onSubmit(saveTitle)
                TextField("Notes", text: $notes, axis: .vertical)
                    .lineLimit(3...)
                    .focused($focus, equals: .notes)
            } footer: {
                Text("Type #tag in the title to add a tag.")
            }

            Section("Priority") {
                Picker("Quadrant", selection: Binding(get: { item.quadrant }, set: { store.move(item, to: $0) })) {
                    ForEach(Quadrant.allCases, id: \.self) { quadrant in
                        Text(store.names.title(quadrant)).tag(quadrant)
                    }
                }
                Picker("Rank", selection: Binding(get: { item.rank }, set: { store.setRank(item, $0) })) {
                    ForEach(Rank.allCases, id: \.self) { rank in
                        Text(rank.displayName).tag(rank)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Toggle("Due Date", isOn: Binding(
                    get: { item.dueDate != nil },
                    set: { on in
                        store.setDue(item, on ? Calendar.current.startOfDay(for: Date()) : nil, hasTime: false)
                    }
                ))
                if let due = item.dueDate {
                    DatePicker("Date", selection: Binding(
                        get: { due }, set: { store.setDue(item, $0, hasTime: item.dueHasTime) }
                    ), displayedComponents: .date)
                    Toggle("Time", isOn: Binding(
                        get: { item.dueHasTime },
                        set: { on in
                            let date = on ? Self.nextHour(on: due) : Calendar.current.startOfDay(for: due)
                            store.setDue(item, date, hasTime: on)
                        }
                    ))
                    if item.dueHasTime {
                        DatePicker("Time", selection: Binding(
                            get: { due }, set: { store.setDue(item, $0, hasTime: true) }
                        ), displayedComponents: .hourAndMinute)
                    }
                }
            }

            if !item.tagNames.isEmpty {
                Section("Tags") {
                    Text(item.tagNames.map { "#\($0)" }.joined(separator: " "))
                        .foregroundStyle(.tint)
                }
            }

            Section {
                Button(item.isCompleted ? "Mark as Open" : "Complete") {
                    store.toggleComplete(item)
                }
                Button("Delete Item", role: .destructive) {
                    confirmingDelete = true
                }
            }
        }
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            title = item.title
            notes = item.notes
        }
        .onChange(of: focus) { old, _ in
            if old == .title { saveTitle() }
            if old == .notes { store.setNotes(item, notes) }
        }
        .onChange(of: item.title) { _, new in
            if focus != .title { title = new }
        }
        .onChange(of: item.notes) { _, new in
            if focus != .notes { notes = new }
        }
        .onDisappear {
            saveTitle()
            store.setNotes(item, notes)
        }
        .confirmationDialog("Delete “\(item.title)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.delete(item)
                dismiss()
            }
        } message: {
            let count = store.descendantCount(of: item)
            if count > 0 {
                Text("Its \(count) sub-item\(count == 1 ? "" : "s") will be deleted too.")
            }
        }
    }

    private func saveTitle() {
        title = store.rename(item, to: title)
    }

    /// The start of the next hour on the day of `date`, for a new due time.
    private static func nextHour(on date: Date, now: Date = Date()) -> Date {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: now)
        let start = calendar.startOfDay(for: date)
        return calendar.date(bySettingHour: min(hour + 1, 23), minute: 0, second: 0, of: start) ?? start
    }
}
