import Testing
@testable import Rem

/// The inspector saves only the text that the user changed, never an old copy of the item.
@MainActor
struct TextDraftTests {
    @Test func textTheUserTypedIsAnEditToSave() {
        var draft = TextDraft("Milk")
        draft.text = "Milk and eggs"
        #expect(draft.edit == "Milk and eggs")
    }

    /// Type, save, then Undo: the item has "Milk" again, but the field still shows the saved
    /// text. Closing the field must not save that old copy over the Undo (#25).
    @Test func aSavedEditIsNotSavedAgain() {
        var draft = TextDraft("Milk")
        draft.text = "Milk and eggs"
        draft.saved()
        #expect(draft.edit == nil)
    }

    /// `rem edit` or a sync changes the notes while the field shows them.
    @Test func aNewValueFromTheItemIsShownAndIsNotAnEdit() {
        var draft = TextDraft("Milk")
        draft.show("Oat milk")
        #expect(draft.text == "Oat milk")
        #expect(draft.edit == nil)
    }
}
