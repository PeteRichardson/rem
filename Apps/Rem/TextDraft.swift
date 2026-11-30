/// Text in an inspector field, and the value that the field showed last from the item.
struct TextDraft: Equatable {
    var text: String
    private var shown: String

    init(_ value: String = "") {
        text = value
        shown = value
    }

    /// The text to save, or nil when it is the same as the value that the field showed.
    var edit: String? { text == shown ? nil : text }

    /// Shows a value from the item. It replaces the text, and it is not an edit.
    mutating func show(_ value: String) {
        text = value
        shown = value
    }

    /// Records that the item now has `text`, so that the same text is not saved again.
    mutating func saved() { shown = text }
}
