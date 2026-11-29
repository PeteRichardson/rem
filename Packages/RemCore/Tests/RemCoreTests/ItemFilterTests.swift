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
        let new = NewItem(quickEntry: "ui Call the bank #home")
        #expect(new.title == "Call the bank")
        #expect(new.quadrant == .doFirst && new.rank == .normal)
        #expect(new.tags == ["#home"])
    }

    @Test func oneWordIsATitleNotAPriority() {
        let new = NewItem(quickEntry: "ui")
        #expect(new.title == "ui" && new.quadrant == nil)
    }
}
