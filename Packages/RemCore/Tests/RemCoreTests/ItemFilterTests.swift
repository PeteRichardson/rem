import Foundation
import Testing
@testable import RemCore

struct ItemFilterTests {
    @Test func allShowsTopLevelItemsWithVisibleChildren() throws {
        let f = try Fixture()
        let trip = try f.add("Trip")
        let flight = try f.add("Flight", under: trip)
        let old = try f.add("Old", under: trip)
        try f.repo.complete(old)
        f.clock += 2 * 86_400
        let items = try f.repo.allItems()
        #expect(ItemFilter.all.roots(items, now: f.clock, calendar: f.repo.calendar).map(\.title) == ["Trip"])
        #expect(ItemFilter.all.children(of: trip, now: f.clock, calendar: f.repo.calendar) == [flight])
    }

    @Test func todayHasOpenItemsDueTodayOrBeforeOnce() throws {
        let f = try Fixture()
        let calendar = f.repo.calendar
        let parent = try f.add("Parent")
        let child = try f.add("Child", under: parent)
        let later = try f.add("Later")
        let today = calendar.startOfDay(for: f.clock)
        try f.repo.edit(parent, dueDate: .some(today))
        try f.repo.edit(child, dueDate: .some(today))
        try f.repo.edit(later, dueDate: .some(today + 3 * 86_400))
        let roots = ItemFilter.today.roots(try f.repo.allItems(), now: f.clock, calendar: calendar)
        #expect(roots.map(\.title) == ["Parent"])
    }

    @Test func doneIsFlatAndNewestFirst() throws {
        let f = try Fixture()
        let a = try f.add("A")
        let b = try f.add("B", under: a)
        try f.repo.complete(b)
        f.clock += 10
        try f.repo.complete(a)
        let roots = ItemFilter.done.roots(try f.repo.allItems(), now: f.clock, calendar: f.repo.calendar)
        #expect(roots.map(\.title) == ["A", "B"])
        #expect(ItemFilter.done.children(of: a).isEmpty)
    }

    @Test func quadrantAndTagFilters() throws {
        let f = try Fixture()
        try f.add("Low", .uil)
        try f.add("High", .uih)
        try f.add("Plan", .nui)
        let home = try f.add("Home", tags: ["home"])
        try f.add("Sub", under: home, tags: ["home"])
        let items = try f.repo.allItems()
        let calendar = f.repo.calendar
        #expect(ItemFilter.quadrant(.doFirst).roots(items, now: f.clock, calendar: calendar).map(\.title)
                == ["High", "Low"])
        #expect(ItemFilter.tag("home").roots(items, now: f.clock, calendar: calendar).map(\.title) == ["Home"])
    }

    @Test func aSortOrdersTheTopLevelOfEachView() throws {
        let f = try Fixture()
        let calendar = f.repo.calendar
        let parent = try f.add("Parent", .nuni, tags: ["home"])
        let oldChild = try f.add("Old child", under: parent, .nuni)
        let newChild = try f.add("New child", under: parent, .uih)
        try f.add("Urgent", .uih, tags: ["home"])
        let items = try f.repo.allItems()
        for filter in [ItemFilter.all, .tag("home")] {
            #expect(filter.roots(items, sort: .priority, now: f.clock, calendar: calendar).map(\.title)
                    == ["Urgent", "Parent"])
            #expect(filter.roots(items, sort: .oldestFirst, now: f.clock, calendar: calendar).map(\.title)
                    == ["Parent", "Urgent"])
        }
        // Sub-items are done in order: they stay in manual order, not in priority order.
        #expect(ItemFilter.all.children(of: parent, now: f.clock, calendar: calendar) == [oldChild, newChild])
    }

    @Test func aCompletedSubItemKeepsItsPlace() throws {
        let f = try Fixture()
        let calendar = f.repo.calendar
        let trip = try f.add("Trip", .ui)
        let book = try f.add("Book", under: trip)
        let pack = try f.add("Pack", under: trip)
        try f.repo.complete(book)
        #expect(ItemFilter.all.children(of: trip, now: f.clock, calendar: calendar) == [book, pack])
    }

    @Test func doneKeepsTheCompletionOrderWithASort() throws {
        let f = try Fixture()
        let old = try f.add("Old")
        let new = try f.add("New")
        try f.repo.complete(new)
        f.clock += 10
        try f.repo.complete(old)
        let roots = ItemFilter.done.roots(try f.repo.allItems(), sort: .newestFirst, now: f.clock,
                                          calendar: f.repo.calendar)
        #expect(roots.map(\.title) == ["Old", "New"])
        #expect(!ItemFilter.done.usesSort)
        #expect(ItemFilter.all.usesSort)
    }

    @Test func newItemValuesMatchTheFilter() {
        #expect(ItemFilter.quadrant(.plan).newItem(title: "x").quadrant == .plan)
        #expect(ItemFilter.tag("home").newItem(title: "x").tags == ["home"])
        #expect(ItemFilter.today.newItem(title: "x").dueDate != nil)
        #expect(ItemFilter.all.newItem(title: "x").quadrant == nil)
    }

    @Test func overdueRules() throws {
        let f = try Fixture()
        let calendar = f.repo.calendar
        let item = try f.add("Pay")
        let today = calendar.startOfDay(for: f.clock)
        try f.repo.edit(item, dueDate: .some(today), dueHasTime: false)
        #expect(!item.isOverdue(now: f.clock, calendar: calendar))
        #expect(item.isOverdue(now: today + 86_400, calendar: calendar))
        try f.repo.edit(item, dueDate: .some(f.clock - 60), dueHasTime: true)
        #expect(item.isOverdue(now: f.clock, calendar: calendar))
    }
}

struct QuickEntryTests {
    @Test func priorityAndTags() {
        let new = NewItem(quickEntry: "ui Call the bank #home", names: QuadrantNames())
        #expect(new.title == "Call the bank")
        #expect(new.quadrant == .doFirst && new.rank == .normal)
        #expect(new.tags == ["home"])
    }

    @Test func oneWordIsATitleNotAPriority() {
        let new = NewItem(quickEntry: "ui", names: QuadrantNames())
        #expect(new.title == "ui" && new.quadrant == nil)
    }
}

/// Quick entry with the user's quadrant titles (#30).
struct QuickEntryTitleTests {
    let names = QuadrantNames.urgentHighNormalLow

    @Test func aTitleSetsTheQuadrantWithTheNormalRank() {
        let new = NewItem(quickEntry: "urgent Call the bank #home", names: names)
        #expect(new.title == "Call the bank")
        #expect(new.quadrant == .doFirst && new.rank == .normal)
        #expect(new.tags == ["home"])
    }

    @Test func aTNameStillWorks() {
        let new = NewItem(quickEntry: "nuih Book flights", names: names)
        #expect(new.title == "Book flights")
        #expect(new.quadrant == .plan && new.rank == .high)
    }

    @Test(arguments: ["Plan the trip", "Do the laundry", "delegate the report", "ELIMINATE ads"])
    func aBuiltInNameStaysInTheTitle(_ text: String) {
        let new = NewItem(quickEntry: text, names: names)
        #expect(new.title == text)
        #expect(new.quadrant == nil && new.rank == nil)
    }

    @Test func oneWordIsATitleNotAPriority() {
        let new = NewItem(quickEntry: "Low", names: names)
        #expect(new.title == "Low" && new.quadrant == nil)
    }

    /// Issue #31: a sign after one of the user's titles sets the rank.
    @Test func aSignAfterATitleSetsTheRank() {
        let new = NewItem(quickEntry: "Urgent+ Call the bank", names: names)
        #expect(new.title == "Call the bank")
        #expect(new.quadrant == .doFirst && new.rank == .high)
    }

    @Test(arguments: ["Plan+ the trip", "do- the laundry"])
    func aSignAfterABuiltInNameStaysInTheTitle(_ text: String) {
        let new = NewItem(quickEntry: text, names: names)
        #expect(new.title == text && new.quadrant == nil)
    }
}
