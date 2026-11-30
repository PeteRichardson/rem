import RemCore
import SwiftData
import SwiftUI

/// The details of the selected item. Each change is saved at once.
struct InspectorView: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        if let item = workspace.selectedItem {
            ItemInspector(item: item).id(item.uuid)
        } else {
            ContentUnavailableView(workspace.selection.isEmpty ? "No Selection" : "\(workspace.selection.count) Items",
                                   systemImage: "sidebar.right",
                                   description: Text("Select one item to see its details."))
        }
    }
}

private struct ItemInspector: View {
    @Environment(AppStore.self) private var store
    @Environment(Workspace.self) private var workspace
    let item: Item

    /// The title and the notes save only a change that the user made, so an old copy does not
    /// replace a newer value (a title typed in the outline row just before the selection moves,
    /// an Undo, `rem edit`, or a sync).
    @State private var title = TextDraft()
    @State private var notes = TextDraft()
    @State private var tagText = ""
    /// The tags that `tagText` showed when it was last set from the item. `saveTags()` applies
    /// only what the user changed from these, so a tag added another way (a #tag in the title,
    /// another device) is not removed.
    @State private var shownTags: Set<String> = []

    var body: some View {
        Form {
            Section {
                ProseField(label: "Title", text: $title.text)
                    .onSubmit(saveTitle)
                ProseField(label: "Notes", text: $notes.text)
                    .lineLimit(3...10)
            }

            Section("Due") {
                Toggle("Due date", isOn: Binding(
                    get: { item.dueDate != nil },
                    set: { on in
                        let date: Date? = on ? Calendar.current.startOfDay(for: Date()) : nil
                        store.perform("Change Due Date") { try $0.edit(item, dueDate: .some(date), dueHasTime: false) }
                    }))
                if item.dueDate != nil {
                    Toggle("At a time", isOn: Binding(
                        get: { item.dueHasTime },
                        set: { on in
                            var date = item.dueDate ?? Date()
                            if !on { date = Calendar.current.startOfDay(for: date) }
                            store.perform("Change Due Date") { try $0.edit(item, dueDate: .some(date), dueHasTime: on) }
                        }))
                    DatePicker("Date", selection: Binding(
                        get: { item.dueDate ?? Date() },
                        set: { date in
                            let value = item.dueHasTime ? date : Calendar.current.startOfDay(for: date)
                            store.perform("Change Due Date") { try $0.edit(item, dueDate: .some(value)) }
                        }),
                               displayedComponents: item.dueHasTime ? [.date, .hourAndMinute] : [.date])
                }
            }

            Section("Priority") {
                Picker("Quadrant", selection: Binding(
                    get: { item.quadrant },
                    set: { q in store.perform("Change Priority") { try $0.setPriority([item], quadrant: q, rank: item.rank) } })) {
                    ForEach(Quadrant.allCases, id: \.self) { Text(store.names.pickerTitle($0)).tag($0) }
                }
                Picker("Rank", selection: Binding(
                    get: { item.rank },
                    set: { r in store.perform("Change Priority") { try $0.setPriority([item], quadrant: item.quadrant, rank: r) } })) {
                    Text("High").tag(Rank.high)
                    Text("Normal").tag(Rank.normal)
                    Text("Low").tag(Rank.low)
                }
                LabeledContent("t priority", value: item.tPriority.name)
            }

            Section("Tags") {
                TextField("Tags", text: $tagText, prompt: Text("home, work"))
                    .onSubmit(saveTags)
            }

            Section("Place") {
                LabeledContent("Parent", value: item.parent?.title ?? "None (top level)")
                if item.parent != nil {
                    Button("Move to Top Level") { workspace.moveToTopLevel(item) }
                }
            }

            Section("Dates") {
                LabeledContent("Created", value: item.createdAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Changed", value: item.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                if let done = item.completedAt {
                    LabeledContent("Completed", value: done.formatted(date: .abbreviated, time: .shortened))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: load)
        .onChange(of: item.title) { _, _ in title.show(item.title) }
        .onChange(of: item.notes) { _, _ in notes.show(item.notes) }
        .onChange(of: item.tagNames) { _, _ in showTags() }
        .onDisappear {
            saveTitle()
            saveNotes()
            saveTags()
        }
        .onChange(of: notes.text) { _, _ in if notes.edit != nil { saveNotesSoon() } }
    }

    @State private var notesTask: Task<Void, Never>?

    private func load() {
        title.show(item.title)
        notes.show(item.notes)
        showTags()
    }

    private func showTags() {
        shownTags = Set(item.tagNames)
        tagText = item.tagNames.joined(separator: ", ")
    }

    private var isLive: Bool { item.modelContext != nil && !item.isDeleted }

    /// "Buy cereal #Groceries" sets the title "Buy cereal" and adds the tag `groceries`.
    /// Text with only tag words keeps the old title.
    private func saveTitle() {
        guard isLive, let edit = title.edit else { return }
        let (value, tags) = TitleParser.split(edit)
        if !value.isEmpty, item.isChanged(byTitle: value, tags: tags) {
            store.perform("Rename Item") { try $0.edit(item, title: value, addingTags: tags) }
        }
        title.show(item.title)
    }

    private func saveNotesSoon() {
        notesTask?.cancel()
        notesTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            saveNotes()
        }
    }

    private func saveNotes() {
        guard isLive, let edit = notes.edit else { return }
        // Not `show(item.notes)`, as for the title: when the save fails, the field keeps the
        // text that the user typed.
        if store.perform("Change Notes", { try $0.edit(item, notes: edit) }) != nil {
            notes.saved()
        }
    }

    private func saveTags() {
        guard isLive else { return }
        let wanted = Set(tagText.split(separator: ",")
            .map { Tag.normalize(String($0)) }
            .filter { !$0.isEmpty })
        let add = wanted.subtracting(shownTags), remove = shownTags.subtracting(wanted)
        guard !add.isEmpty || !remove.isEmpty else { return }
        store.perform("Change Tags") { try $0.updateTags(item, add: Array(add), remove: Array(remove)) }
        shownTags = wanted
    }
}

extension QuadrantNames {
    /// "Do" for the default "DO"; the user's title as the user typed it.
    func pickerTitle(_ quadrant: Quadrant) -> String {
        isCustom(quadrant, .title) ? title(quadrant) : title(quadrant).capitalized
    }
}

/// A text field for prose (title, notes): the label on the left, and the text aligned to the
/// leading edge. A grouped form gives a labeled field a label column and trailing text;
/// `labelsHidden()` turns that off. The row is an `HStack`, because `LabeledContent` puts the
/// label above a multi-line field.
private struct ProseField: View {
    let label: String
    @Binding var text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            TextField(label, text: $text, axis: .vertical)
                .labelsHidden()
        }
    }
}
