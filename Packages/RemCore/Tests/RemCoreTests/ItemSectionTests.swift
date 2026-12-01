import Foundation
import Testing
@testable import RemCore

struct ItemSectionTests {
    @Test func priorityMakesASectionForEachQuadrantAlsoWithNoRows() throws {
        let f = try Fixture()
        try f.add("Eliminate", .nuni)
        try f.add("Do low", .uil)
        try f.add("Do high", .uih)
        // No PLAN item: the PLAN section is empty, so that the user can drop items on it.
        try f.add("Delegate", .uni)
        let sections = ItemSort.priority.sections(try f.repo.allItems())
        #expect(sections.map(\.kind) == [.quadrant(.doFirst), .quadrant(.plan), .quadrant(.delegate),
                                         .quadrant(.eliminate)])
        #expect(sections[0].items.map(\.title) == ["Do high", "Do low"])
        #expect(sections[1].items.isEmpty)
    }

    @Test func completedTopLevelRowsAreInACompletedSectionAtTheEnd() throws {
        let f = try Fixture()
        let done = try f.add("Done", .uih)
        try f.add("Open", .uil)
        let plan = try f.add("Plan", .nui)
        try f.repo.complete(done)
        f.clock += 1
        try f.repo.complete(plan)
        let sections = ItemSort.priority.sections(try f.repo.allItems())
        #expect(sections.map(\.kind).last == .completed)
        #expect(sections[0].items.map(\.title) == ["Open"])
        #expect(sections[1].items.isEmpty)
        #expect(sections.last?.items.map(\.title) == ["Done", "Plan"])
    }

    @Test func onlyTheGivenQuadrantsMakeSections() throws {
        let f = try Fixture()
        try f.add("Plan", .nui)
        let sections = ItemSort.priority.sections(try f.repo.allItems().filter { $0.quadrant == .plan },
                                                  quadrants: [.plan])
        #expect(sections.map(\.kind) == [.quadrant(.plan)])
    }

    @Test func anAgeOrderMakesOneSectionAndACompletedSection() throws {
        let f = try Fixture()
        try f.add("Old", .nuni)
        try f.add("New", .uih)
        let done = try f.add("Done", .ui)
        try f.repo.complete(done)
        let sections = ItemSort.newestFirst.sections(try f.repo.allItems())
        #expect(sections.map(\.kind) == [.all, .completed])
        #expect(sections[0].quadrant == nil)
        #expect(sections[0].items.map(\.title) == ["New", "Old"])
    }

    @Test func noRowsMakeEmptyQuadrantSectionsOnlyInThePriorityOrder() {
        #expect(ItemSort.priority.sections([]).count == Quadrant.allCases.count)
        #expect(ItemSort.oldestFirst.sections([]).isEmpty)
        #expect(ItemSort.newestFirst.sections([]).isEmpty)
    }
}
