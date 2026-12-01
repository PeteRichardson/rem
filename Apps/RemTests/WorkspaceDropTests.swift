import Foundation
import RemCore
import Testing
@testable import Rem

/// A drag between rows of the outline (issue #28). In the Priority order, a drop in a
/// quadrant section changes the priority, so that the row stays where the user dropped it.
@MainActor
struct WorkspaceDropTests {
    let store: AppStore
    let workspace: Workspace
    let high: Item, normal: Item, plan: Item

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "rem-tests-\(UUID().uuidString)")
            .appending(path: "Rem.store")
        store = AppStore(environment: [StoreLocation.overrideVariable: url.path])
        let defaults = try #require(UserDefaults(suiteName: "rem-tests-\(UUID().uuidString)"))
        workspace = Workspace(store: store, defaults: defaults)
        workspace.sort = .priority
        high = try store.repo.add(NewItem(title: "high", quadrant: .doFirst, rank: .high))
        normal = try store.repo.add(NewItem(title: "normal", quadrant: .doFirst, rank: .normal))
        plan = try store.repo.add(NewItem(title: "plan", quadrant: .plan, rank: .normal))
    }

    private func section(_ quadrant: Quadrant) throws -> ItemSection {
        try #require(workspace.sections.first { $0.quadrant == quadrant })
    }

    @Test func theOutlineHasASectionForEachQuadrant() {
        #expect(workspace.sections.map(\.kind) == Quadrant.allCases.map { .quadrant($0) })
    }

    @Test func aDropAtTheTopOfASectionMovesTheItemThereWithTheHighRank() throws {
        #expect(workspace.drop([plan.uuid.uuidString], at: 0, in: try section(.doFirst)))
        #expect(plan.tPriority == .uih)
        #expect(try section(.doFirst).items.map(\.title) == ["plan", "high", "normal"])
    }

    @Test func aDropOfASelectedRowMovesTheSelection() throws {
        workspace.selection = [high.uuid, normal.uuid]
        #expect(workspace.drop([high.uuid.uuidString], at: 1, in: try section(.plan)))
        #expect([high, normal].map(\.quadrant) == [.plan, .plan])
        #expect([high, normal].map(\.rank) == [.low, .low])
    }

    @Test func aDropInTheCompletedSectionChangesNothing() throws {
        try store.repo.complete(normal)
        let completed = try #require(workspace.sections.last)
        #expect(completed.kind == .completed)
        #expect(!workspace.drop([plan.uuid.uuidString], at: 0, in: completed))
        #expect(plan.tPriority == .nui)
    }

    @Test func moveUpPassesASubItemOfAnotherRank() throws {
        let first = try store.repo.add(NewItem(title: "first", rank: .high), parent: plan)
        let second = try store.repo.add(NewItem(title: "second", rank: .low), parent: plan)
        workspace.selection = [second.uuid]
        #expect(workspace.canMoveUp)
        workspace.moveUp()
        #expect(plan.sortedChildren == [second, first])
    }
}
