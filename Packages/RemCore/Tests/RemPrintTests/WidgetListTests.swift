import Foundation
import RemCore
import SwiftData
import Testing
@testable import RemPrint

/// The desktop widgets' sections: the same sections and items as the printed label.
@MainActor
struct WidgetListTests {
    let container: ModelContainer
    let repo: ItemRepository

    init() throws {
        container = try RemStore.makeContainer(.inMemory)
        repo = ItemRepository(container: container)
    }

    @discardableResult
    func add(_ title: String, _ quadrant: Quadrant, under parent: Item? = nil, done: Bool = false) throws -> Item {
        let item = try repo.add(NewItem(title: title, quadrant: quadrant), parent: parent)
        item.isCompleted = done
        return item
    }

    @Test func sectionsFollowTheLabelWithTheEmptyQuadrantsToo() throws {
        let call = try add("Call", .doFirst)
        let trip = try add("Plan trip", .plan)
        let book = try add("Book hotel", .plan, under: trip)
        try add("Old", .plan, done: true)
        try add("Paid", .plan, under: trip, done: true)

        let list = WidgetList(try PrintJob.view(.all, repo: repo, names: QuadrantNames()))

        #expect(list.sections == [
            .init(title: "URGENT/IMPORTANT", quadrant: .doFirst,
                  items: [.init(id: call.uuid, title: "Call", depth: 0)]),
            .init(title: "NOT URGENT/IMPORTANT", quadrant: .plan, items: [
                .init(id: trip.uuid, title: "Plan trip", depth: 0),
                .init(id: book.uuid, title: "Book hotel", depth: 1),
            ]),
            .init(title: "URGENT/NOT IMPORTANT", quadrant: .delegate, items: []),
            .init(title: "NOT URGENT/NOT IMPORTANT", quadrant: .eliminate, items: []),
        ])
        #expect(list.section(.plan)?.items.count == 2)
    }

    // MARK: - Fit the list widget

    static func item(_ title: String, _ depth: Int = 0) -> OutlineItem {
        OutlineItem(id: nil, title: title, depth: depth)
    }

    /// DO: a / PLAN: b, c / DELEGATE: (empty) — five lines when the empty section is left out.
    let list = WidgetList(sections: [
        .init(title: "DO", quadrant: .doFirst, items: [item("a")]),
        .init(title: "PLAN", quadrant: .plan, items: [item("b"), item("c", 1)]),
        .init(title: "DELEGATE", quadrant: .delegate, items: []),
    ])

    @Test func allFitsWithNoMoreLineAndNoEmptySection() {
        let fit = list.fitting(lines: 5)
        #expect(fit.sections.map(\.title) == ["DO", "PLAN"])
        #expect(fit.sections[1].items.count == 2)
        #expect(fit.hiddenItems == 0)
    }

    @Test func emptySectionsShowWhenAsked() {
        // When items are selected, every quadrant heading is a place to move them to.
        let fit = list.fitting(lines: 6, emptySections: true)
        #expect(fit.sections.map(\.title) == ["DO", "PLAN", "DELEGATE"])
        #expect(fit.hiddenItems == 0)
    }

    @Test func cutListKeepsOneLineForMoreAndDropsAHeadingWithNoItems() {
        // Four lines: three rows and "+ N more". The third row is the PLAN heading with
        // no items under it, so it goes too.
        let fit = list.fitting(lines: 4)
        #expect(fit.sections == [.init(title: "DO", quadrant: .doFirst, items: [Self.item("a")])])
        #expect(fit.hiddenItems == 2)
    }

    @Test func cutInsideASectionKeepsItsHeading() {
        // Six lines with the empty section, in five: DO, a, PLAN, b and "+ 1 more".
        let fit = list.fitting(lines: 5, emptySections: true)
        #expect(fit.sections.map(\.title) == ["DO", "PLAN"])
        #expect(fit.sections[1].items == [Self.item("b")])
        #expect(fit.hiddenItems == 1)
    }

    @Test func noRoomShowsOnlyTheMoreLine() {
        let fit = list.fitting(lines: 1)
        #expect(fit.sections.isEmpty)
        #expect(fit.hiddenItems == 3)
    }

    // MARK: - Fit one cell of the quadrant widget

    @Test func aCellKeepsOneLineForMore() {
        let cell = WidgetList.Section(title: "DO", quadrant: .doFirst, items: [Self.item("a"), Self.item("b"), Self.item("c")])
        let fit = cell.fitting(lines: 2)
        #expect(fit.items == [Self.item("a")])
        #expect(fit.hiddenItems == 2)
        #expect(cell.fitting(lines: 3).hiddenItems == 0)
    }
}
