import Foundation
import Testing
@testable import RemCore

struct ItemSortTests {
    @Test func priorityIsQuadrantOrderThenRank() throws {
        let f = try Fixture()
        try f.add("Eliminate", .nuni)
        try f.add("Plan low", .nuil)
        try f.add("Do normal", .ui)
        try f.add("Delegate high", .unih)
        try f.add("Do high", .uih)
        try f.add("Plan high", .nuih)
        let sorted = ItemSort.priority.sorted(try f.repo.allItems())
        #expect(sorted.map(\.title) == ["Do high", "Do normal", "Plan high", "Plan low", "Delegate high", "Eliminate"])
    }

    @Test func priorityUsesManualOrderForATie() throws {
        let f = try Fixture()
        let first = try f.add("First", .ui)
        let second = try f.add("Second", .ui)
        try f.repo.move(second, to: .before(first))
        #expect(ItemSort.priority.sorted(try f.repo.allItems()).map(\.title) == ["Second", "First"])
    }

    @Test func ageOrdersUseTheCreationDate() throws {
        let f = try Fixture()
        let old = try f.add("Old", .nuni)
        try f.add("Middle", .uih)
        try f.add("New", .nui)
        // A manual move has no effect on an age order.
        try f.repo.move(old, to: .under(nil))
        let items = try f.repo.allItems()
        #expect(ItemSort.oldestFirst.sorted(items).map(\.title) == ["Old", "Middle", "New"])
        #expect(ItemSort.newestFirst.sorted(items).map(\.title) == ["New", "Middle", "Old"])
    }

    @Test func openItemsStayAboveCompletedItems() throws {
        let f = try Fixture()
        let done = try f.add("Done", .uih)
        try f.add("Open", .nuni)
        try f.repo.complete(done)
        for sort in ItemSort.allCases {
            #expect(sort.sorted(try f.repo.allItems()).map(\.title) == ["Open", "Done"])
        }
    }

    @Test func theCycleVisitsEachOrderThenStartsAgain() {
        #expect(ItemSort.fallback == .priority)
        #expect(ItemSort.priority.next == .oldestFirst)
        #expect(ItemSort.oldestFirst.next == .newestFirst)
        #expect(ItemSort.newestFirst.next == .priority)
    }

    @Test func titles() {
        #expect(ItemSort.allCases.map(\.title) == ["Priority", "Oldest First", "Newest First"])
    }

    @Test func onlyItemsAtTheSamePlaceTie() throws {
        let f = try Fixture()
        let a = try f.add("A", .ui)
        let b = try f.add("B", .ui)
        let high = try f.add("High", .uih)
        #expect(ItemSort.priority.ties(a, b))
        #expect(!ItemSort.priority.ties(a, high))
        #expect(!ItemSort.oldestFirst.ties(a, b))
        #expect(!ItemSort.newestFirst.ties(a, b))
        try f.repo.complete(b)
        #expect(!ItemSort.priority.ties(a, b))
    }

    @Test func theOrderIsKeptInTheDefaults() throws {
        let defaults = try #require(UserDefaults(suiteName: "rem-tests-\(UUID().uuidString)"))
        #expect(ItemSort.resolve(defaults: defaults) == .priority)
        ItemSort.newestFirst.save(to: defaults)
        #expect(ItemSort.resolve(defaults: defaults) == .newestFirst)
        defaults.set("bogus", forKey: ItemSort.key)
        #expect(ItemSort.resolve(defaults: defaults) == .priority)
    }
}
