import Foundation
import Testing
@testable import RemCore

struct ItemSectionTests {
    @Test func priorityMakesOneSectionForEachQuadrantWithRows() throws {
        let f = try Fixture()
        try f.add("Eliminate", .nuni)
        try f.add("Do low", .uil)
        try f.add("Do high", .uih)
        // No PLAN item, so no PLAN section.
        try f.add("Delegate", .uni)
        let sections = ItemSort.priority.sections(try f.repo.allItems())
        #expect(sections.map(\.quadrant) == [.doFirst, .delegate, .eliminate])
        #expect(sections[0].items.map(\.title) == ["Do high", "Do low"])
    }

    @Test func completedRowsAreAtTheEndOfTheirQuadrant() throws {
        let f = try Fixture()
        let done = try f.add("Done", .uih)
        try f.add("Open", .uil)
        try f.add("Plan", .nui)
        try f.repo.complete(done)
        let sections = ItemSort.priority.sections(try f.repo.allItems())
        #expect(sections.map(\.quadrant) == [.doFirst, .plan])
        #expect(sections[0].items.map(\.title) == ["Open", "Done"])
    }

    @Test func anAgeOrderMakesOneSection() throws {
        let f = try Fixture()
        try f.add("Old", .nuni)
        try f.add("New", .uih)
        let sections = ItemSort.newestFirst.sections(try f.repo.allItems())
        #expect(sections.count == 1)
        #expect(sections[0].quadrant == nil)
        #expect(sections[0].items.map(\.title) == ["New", "Old"])
    }

    @Test func noRowsMakeNoSections() {
        for sort in ItemSort.allCases {
            #expect(sort.sections([]).isEmpty)
        }
    }
}
