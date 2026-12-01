import RemCore
import SwiftUI

/// The sheet for a new top-level item. The title can have #tags, and can start with a `t`
/// priority or a quadrant title that the user set ("ui Call the bank", "Urgent Call the bank");
/// that priority wins over the pickers.
struct NewItemSheet: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var notes = ""
    /// The same default as `ItemRepository.add`.
    @State private var quadrant = Quadrant.delegate
    @State private var rank = Rank.normal
    @FocusState private var titleFocused: Bool

    private var entry: NewItem {
        var new = NewItem(quickEntry: text, names: store.names)
        new.quadrant = new.quadrant ?? quadrant
        new.rank = new.rank ?? rank
        new.notes = notes
        return new
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $text)
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit(add)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...)
                } footer: {
                    Text("Type #tag in the title to add a tag.")
                }
                Section("Priority") {
                    Picker("Quadrant", selection: $quadrant) {
                        ForEach(Quadrant.allCases, id: \.self) { quadrant in
                            Text(store.names.title(quadrant)).tag(quadrant)
                        }
                    }
                    Picker("Rank", selection: $rank) {
                        ForEach(Rank.allCases, id: \.self) { rank in
                            Text(rank.displayName).tag(rank)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("New Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(entry.title.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        // A swipe down does not lose a title that the user typed.
        .interactiveDismissDisabled(!text.isEmpty || !notes.isEmpty)
        .onAppear { titleFocused = true }
    }

    private func add() {
        guard !entry.title.isEmpty else { return }
        store.add(entry)
        dismiss()
    }
}
