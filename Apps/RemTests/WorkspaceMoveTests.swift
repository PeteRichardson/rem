import Foundation
import RemCore
import Testing
@testable import Rem

/// A drag in the main window moves the selection when the dragged row is selected, as in
/// the Finder: for example several items dragged onto a quadrant in the sidebar.
@MainActor
struct WorkspaceMoveTests {
    let workspace: Workspace
    let a: Item, b: Item, c: Item

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "rem-tests-\(UUID().uuidString)")
            .appending(path: "Rem.store")
        let store = AppStore(environment: [StoreLocation.overrideVariable: url.path])
        workspace = Workspace(store: store)
        a = try store.repo.add(NewItem(title: "a", quadrant: .doFirst))
        b = try store.repo.add(NewItem(title: "b", quadrant: .doFirst))
        c = try store.repo.add(NewItem(title: "c", quadrant: .doFirst))
    }

    @Test func aDragOfASelectedRowMovesTheSelection() {
        workspace.selection = [a.uuid, b.uuid]
        #expect(workspace.drop([a.uuid.uuidString], on: .plan))
        #expect([a, b, c].map(\.quadrant) == [.plan, .plan, .doFirst])
    }

    @Test func aDragOfARowThatIsNotSelectedMovesOnlyThatRow() {
        workspace.selection = [a.uuid, b.uuid]
        #expect(workspace.drop([c.uuid.uuidString], on: .plan))
        #expect([a, b, c].map(\.quadrant) == [.doFirst, .doFirst, .plan])
    }
}
