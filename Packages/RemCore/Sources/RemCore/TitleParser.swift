/// Reads the #tag words in a title that the user types. All title entry points use it: the
/// main window, the inspector, the menu-bar quick entry, `rem add` and `rem edit --title`.
public enum TitleParser {
    /// "Buy cereal #Groceries" -> title "Buy cereal", tags ["groceries"]. A word is a tag when it
    /// starts with # and has a name after the #, so a lone "#" and "C#" stay in the title.
    /// The tags are normalized (`Tag.normalize`) and each one is given once. The title can be
    /// empty when the text has only tag words.
    public static func split(_ text: String) -> (title: String, tags: [String]) {
        var words: [Substring] = []
        var tags: [String] = []
        for word in text.split(whereSeparator: \.isWhitespace) {
            let name = word.hasPrefix("#") ? Tag.normalize(String(word)) : ""
            if name.isEmpty {
                words.append(word)
            } else if !tags.contains(name) {
                tags.append(name)
            }
        }
        return (words.joined(separator: " "), tags)
    }
}

public extension Item {
    /// Whether a typed title (as `TitleParser.split` gives it) changes this item: a new title,
    /// or a tag that the item does not have. The app saves only then, so that a field that
    /// loses focus with no change makes no undo step.
    func isChanged(byTitle title: String, tags: [String]) -> Bool {
        title != self.title || tags.contains { name in !(self.tags ?? []).contains { $0.name == name } }
    }
}
