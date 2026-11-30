import Foundation
import RemCore
import Testing
@testable import Rem

/// The order of the outline: View ▸ Sort By, the key that cycles the orders, and the moves
/// that use the order on the screen.
@MainActor
struct WorkspaceSortTests {
    let store: AppStore
    let defaults: UserDefaults
    let workspace: Workspace
    let a: Item, b: Item, c: Item

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "rem-tests-\(UUID().uuidString)")
            .appending(path: "Rem.store")
        store = AppStore(environment: [StoreLocation.overrideVariable: url.path])
        defaults = try #require(UserDefaults(suiteName: "rem-tests-\(UUID().uuidString)"))
        workspace = Workspace(store: store, defaults: defaults)
        // Made in this order; the priority order is c, a, b.
        a = try store.repo.add(NewItem(title: "a", quadrant: .doFirst, rank: .normal))
        b = try store.repo.add(NewItem(title: "b", quadrant: .doFirst, rank: .normal))
        c = try store.repo.add(NewItem(title: "c", quadrant: .doFirst, rank: .high))
    }

    @Test func theFirstOrderIsPriority() {
        #expect(workspace.sort == .priority)
    }

    @Test func theCycleChangesTheOrderAndANewWindowKeepsIt() {
        workspace.cycleSort()
        #expect(workspace.sort == .oldestFirst)
        workspace.cycleSort()
        #expect(workspace.sort == .newestFirst)
        #expect(Workspace(store: store, defaults: defaults).sort == .newestFirst)
        workspace.cycleSort()
        #expect(workspace.sort == .priority)
    }

    @Test func moveUpPassesTheRowAboveInTheSameRank() {
        workspace.selection = [b.uuid]
        workspace.moveUp()
        #expect(ItemSort.priority.sorted([a, b, c]).map(\.title) == ["c", "b", "a"])
    }

    @Test func moveUpDoesNotPassARowOfAnotherRank() {
        workspace.selection = [a.uuid]
        #expect(!workspace.canMoveUp)
        workspace.moveUp()
        #expect(ItemSort.priority.sorted([a, b, c]).map(\.title) == ["c", "a", "b"])
    }

    @Test func anAgeOrderHasNoManualMoves() {
        workspace.sort = .oldestFirst
        workspace.selection = [b.uuid]
        #expect(!workspace.canMoveUp)
        #expect(!workspace.canMoveDown)
        workspace.moveUp()
        #expect(ItemSort.priority.sorted([a, b, c]).map(\.title) == ["c", "a", "b"])
    }

    @Test func indentUsesTheRowAboveOnTheScreen() {
        // In priority order, c is above a.
        workspace.selection = [a.uuid]
        workspace.indent()
        #expect(a.parent === c)
    }
}
