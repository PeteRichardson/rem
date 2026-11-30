import Foundation
import SwiftData
import Testing
@testable import RemCore

/// A repository on a new in-memory store, with a clock that the test can move.
final class Fixture {
    let container: ModelContainer
    let repo: ItemRepository
    var clock: Date

    init(start: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws {
        container = try RemStore.makeContainer(.inMemory)
        clock = start
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let context = ModelContext(container)
        repo = ItemRepository(context: context, now: { Date() }, calendar: calendar)
        repo.now = { [unowned self] in self.clock }
    }

    /// Adds an item, then moves the clock one second so creation dates differ.
    @discardableResult
    func add(_ title: String, under parent: Item? = nil, _ priority: TPriority? = nil,
             tags: [String] = []) throws -> Item {
        let item = try repo.add(NewItem(title: title, quadrant: priority?.quadrant, rank: priority?.rank, tags: tags),
                                parent: parent)
        clock += 1
        return item
    }
}

struct ItemRepositoryTests {
    @Test func addRejectsEmptyTitle() throws {
        let f = try Fixture()
        #expect(throws: RemError.emptyTitle) { try f.repo.add(NewItem(title: "   ")) }
    }

    @Test func newItemDefaultsAndChildInheritsQuadrantNotRank() throws {
        let f = try Fixture()
        let top = try f.add("Top")
        #expect(top.quadrant == .eliminate)
        #expect(top.rank == .normal)

        let parent = try f.add("Parent", .uih)
        let child = try f.add("Child", under: parent)
        #expect(child.quadrant == .doFirst)
        #expect(child.rank == .normal)
        #expect(child.parent === parent)
        #expect(parent.sortedChildren.map(\.title) == ["Child"])

        let lowChild = try f.add("Low child", under: parent, .uil)
        #expect(lowChild.rank == .low)
    }

    @Test func rootsAreInManualOrder() throws {
        let f = try Fixture()
        try f.add("A"); try f.add("B"); try f.add("C")
        #expect(try f.repo.roots().map(\.title) == ["A", "B", "C"])
    }

    @Test func moveBeforeAfterAndUnder() throws {
        let f = try Fixture()
        let a = try f.add("A"), b = try f.add("B"), c = try f.add("C")

        try f.repo.move(c, to: .before(a))
        #expect(try f.repo.roots().map(\.title) == ["C", "A", "B"])

        try f.repo.move(c, to: .after(a))
        #expect(try f.repo.roots().map(\.title) == ["A", "C", "B"])

        try f.repo.move(b, to: .under(a))
        #expect(try f.repo.roots().map(\.title) == ["A", "C"])
        #expect(a.sortedChildren.map(\.title) == ["B"])

        try f.repo.move(b, to: .under(nil))
        #expect(try f.repo.roots().map(\.title) == ["A", "C", "B"])
    }

    @Test func moveBeforeASubItemReparents() throws {
        let f = try Fixture()
        let parent = try f.add("Parent")
        let child = try f.add("Child", under: parent)
        let loose = try f.add("Loose")
        try f.repo.move(loose, to: .before(child))
        #expect(parent.sortedChildren.map(\.title) == ["Loose", "Child"])
    }

    @Test func manyMovesStayOrdered() throws {
        let f = try Fixture()
        let a = try f.add("A"), b = try f.add("B")
        // Halving the gap 60 times would use up Double precision without a renumber.
        for _ in 0..<60 {
            try f.repo.move(b, to: .before(a))
            try f.repo.move(a, to: .before(b))
        }
        #expect(try f.repo.roots().map(\.title) == ["A", "B"])
    }

    @Test func moveRefusesCycles() throws {
        let f = try Fixture()
        let a = try f.add("A")
        let b = try f.add("B", under: a)
        let c = try f.add("C", under: b)
        #expect(throws: RemError.cycle) { try f.repo.move(a, to: .under(c)) }
        #expect(throws: RemError.cycle) { try f.repo.move(a, to: .under(a)) }
        #expect(throws: RemError.cycle) { try f.repo.move(a, to: .before(c)) }
    }

    @Test func completeNeedsWithChildrenForOpenSubItems() throws {
        let f = try Fixture()
        let parent = try f.add("Parent")
        let child = try f.add("Child", under: parent)
        try f.add("Grandchild", under: child)

        #expect(throws: RemError.openChildren(2)) { try f.repo.complete(parent) }
        #expect(!parent.isCompleted)

        try f.repo.complete(parent, withChildren: true)
        let all = f.repo.descendants(of: parent) + [parent]
        #expect(all.allSatisfy { $0.isCompleted })
        #expect(parent.completedAt == f.clock)
    }

    @Test func completedItemsShowUntilTheEndOfTheDay() throws {
        let f = try Fixture()
        let item = try f.add("Done today")
        try f.add("Open")
        try f.repo.complete(item)
        #expect(try f.repo.roots().count == 2)

        f.clock += 24 * 3600
        #expect(try f.repo.roots().map(\.title) == ["Open"])

        try f.repo.uncomplete(item)
        #expect(try f.repo.roots().count == 2)
    }

    @Test func deleteRemovesSubItems() throws {
        let f = try Fixture()
        let parent = try f.add("Parent")
        let child = try f.add("Child", under: parent)
        try f.add("Grandchild", under: child)
        try f.add("Other")
        try f.repo.delete(parent)
        #expect(try f.repo.allItems().map(\.title) == ["Other"])
    }

    @Test func tagsAreNormalizedAndShared() throws {
        let f = try Fixture()
        let a = try f.add("A", tags: ["#Home", "work"])
        let b = try f.add("B", tags: ["home"])
        #expect(a.tagNames == ["home", "work"])
        #expect(try f.repo.allTags().map(\.name) == ["home", "work"])
        #expect((b.tags ?? []).first === (a.tags ?? []).first { $0.name == "home" })

        try f.repo.updateTags(a, add: ["Errands Today"], remove: ["WORK"])
        #expect(a.tagNames == ["errands-today", "home"])
    }

    @Test func tagGroupsIncludeSubItemsAndUntagged() throws {
        let f = try Fixture()
        let parent = try f.add("Parent", tags: ["home"])
        try f.add("Child", under: parent, tags: ["work"])
        try f.add("Plain")
        let groups = try f.repo.tagGroups()
        #expect(groups.map(\.name) == ["home", "work", nil])
        #expect(groups.map { $0.items.map(\.title) } == [["Parent"], ["Child"], ["Plain"]])
    }

    @Test func gridGroupsTopLevelItemsByQuadrantAndRank() throws {
        let f = try Fixture()
        try f.add("normal", .ui)
        try f.add("low", .uil)
        try f.add("high", .uih)
        let parent = try f.add("plan", .nui)
        try f.add("child of plan", under: parent, .uih)
        let grid = try f.repo.grid()
        #expect(grid[.doFirst]?.map(\.title) == ["high", "normal", "low"])
        #expect(grid[.plan]?.map(\.title) == ["plan"])
        #expect(grid[.delegate]?.isEmpty == true)
    }

    @Test func forestDoesNotRepeatMatchingDescendants() throws {
        let f = try Fixture()
        let parent = try f.add("Parent", tags: ["x"])
        try f.add("Child", under: parent, tags: ["x"])
        let loose = try f.add("Loose", tags: ["x"])
        let roots = try f.repo.forest { $0.tagNames.contains("x") }
        #expect(roots.map(\.title) == ["Parent", "Loose"])
        _ = loose
    }

    @Test func shortIDsAreUniquePrefixes() throws {
        let f = try Fixture()
        // Two IDs with a long shared prefix, and one that is different at once.
        let a = Item(title: "A", uuid: UUID(uuidString: "ABCDEF00-0000-0000-0000-000000000001")!)
        let b = Item(title: "B", uuid: UUID(uuidString: "ABCDEF11-0000-0000-0000-000000000002")!)
        let c = Item(title: "C", uuid: UUID(uuidString: "12345678-0000-0000-0000-000000000003")!)
        for item in [a, b, c] { f.repo.context.insert(item) }
        try f.repo.context.save()

        let ids = try f.repo.shortIDs()
        #expect(ids[a.uuid] == "abcdef0")
        #expect(ids[b.uuid] == "abcdef1")
        #expect(ids[c.uuid] == "123")

        #expect(try f.repo.resolve("123") === c)
        #expect(try f.repo.resolve("ABCDEF1") === b)
        #expect(try f.repo.resolve("12345678-0") === c)
        #expect(throws: RemError.ambiguous("abc", matches: ["abcdef0", "abcdef1"])) { try f.repo.resolve("abc") }
        #expect(throws: RemError.notFound("fff")) { try f.repo.resolve("fff") }
        #expect(throws: RemError.notFound("xyz")) { try f.repo.resolve("xyz") }
    }

    @Test func mergeDuplicatesFromCloudKit() throws {
        let f = try Fixture()
        let context = f.repo.context
        // Two tags with the same name, as two devices can make before they sync.
        let oldTag = Tag(name: "home", createdAt: Date(timeIntervalSince1970: 1))
        let newTag = Tag(name: "home", createdAt: Date(timeIntervalSince1970: 2))
        context.insert(oldTag); context.insert(newTag)

        // Two copies of one item; the newer copy has a child and the new tag.
        let id = UUID()
        let older = Item(title: "Old title", uuid: id)
        older.modifiedAt = Date(timeIntervalSince1970: 10)
        let newer = Item(title: "New title", uuid: id)
        newer.modifiedAt = Date(timeIntervalSince1970: 20)
        context.insert(older); context.insert(newer)
        newer.tags = [newTag]
        let child = Item(title: "Child")
        context.insert(child)
        child.parent = older
        try context.save()

        #expect(try f.repo.mergeDuplicates() == 2)
        let items = try f.repo.allItems()
        #expect(items.count == 2)
        let kept = try #require(items.first { $0.uuid == id })
        #expect(kept.title == "New title")
        #expect(kept.sortedChildren.map(\.title) == ["Child"])
        #expect(try f.repo.allTags().count == 1)
        #expect(kept.tags?.first === oldTag)
        #expect(try f.repo.mergeDuplicates() == 0)
    }

    @Test func editChangesFieldsAndClearsTimeWithNoDate() throws {
        let f = try Fixture()
        let item = try f.add("Old")
        let due = Date(timeIntervalSince1970: 1_900_000_000)
        try f.repo.edit(item, title: "New", notes: "n", dueDate: .some(due), dueHasTime: true)
        #expect(item.title == "New" && item.notes == "n" && item.dueDate == due && item.dueHasTime)
        try f.repo.edit(item, dueDate: .some(nil))
        #expect(item.dueDate == nil && !item.dueHasTime)
        #expect(throws: RemError.emptyTitle) { try f.repo.edit(item, title: " ") }
    }

    @Test func editAddsTagsAndKeepsTheTagsTheItemHas() throws {
        let f = try Fixture()
        _ = try f.add("Other", tags: ["home"])
        let item = try f.add("Buy milk", tags: ["work"])
        try f.repo.edit(item, title: "Buy oat milk", addingTags: ["home", "Urgent"])
        #expect(item.title == "Buy oat milk")
        #expect(item.tagNames == ["home", "urgent", "work"])
        #expect(try f.repo.allTags().map(\.name).sorted() == ["home", "urgent", "work"])
    }

    @Test func typedTitleChangesTheItemOnlyWithANewTitleOrANewTag() throws {
        let f = try Fixture()
        let item = try f.add("Buy milk", tags: ["home"])
        #expect(!item.isChanged(byTitle: "Buy milk", tags: []))
        #expect(!item.isChanged(byTitle: "Buy milk", tags: ["home"]))
        #expect(item.isChanged(byTitle: "Buy oat milk", tags: []))
        #expect(item.isChanged(byTitle: "Buy milk", tags: ["home", "urgent"]))
    }

    @Test func editWithAnEmptyTitleAddsNoTags() throws {
        let f = try Fixture()
        let item = try f.add("Keep")
        #expect(throws: RemError.emptyTitle) { try f.repo.edit(item, title: "", addingTags: ["home"]) }
        #expect(item.title == "Keep" && item.tagNames.isEmpty)
    }

    @Test func widgetCompletesAnItemByItsIDInANewContext() throws {
        let f = try Fixture()
        let trip = try f.add("Trip")
        let hotel = try f.add("Hotel", under: trip)
        let other = try f.add("Other")
        try f.repo.context.save()

        // The widget opens its own context, and knows only the uuid from its last reload.
        let widget = ItemRepository(context: ModelContext(f.container), now: { f.clock })
        let item = try widget.item(withID: trip.uuid)
        try widget.complete(item, withChildren: true)

        let check = ItemRepository(context: ModelContext(f.container))
        #expect(try check.item(withID: trip.uuid).completedAt == f.clock)
        #expect(try check.item(withID: hotel.uuid).isCompleted)
        #expect(try !check.item(withID: other.uuid).isCompleted)
    }

    @Test func unknownIDIsNotFound() throws {
        let f = try Fixture()
        let id = UUID(uuidString: "00000000-0000-0000-0000-0000000000AB")!
        #expect(throws: RemError.notFound("000000000000000000000000000000ab")) { try f.repo.item(withID: id) }
    }
}
