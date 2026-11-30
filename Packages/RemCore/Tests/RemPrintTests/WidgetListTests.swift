import Foundation
import RemCore
import SwiftData
import Testing
@testable import RemPrint

/// The desktop widget's rows: the same sections and items as the printed label.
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

    @Test func rowsFollowTheLabelSectionsAndIndent() throws {
        let call = try add("Call", .doFirst)
        let trip = try add("Plan trip", .plan)
        let book = try add("Book hotel", .plan, under: trip)
        try add("Old", .plan, done: true)
        try add("Paid", .plan, under: trip, done: true)

        let job = try PrintJob.view(.all, repo: repo, names: QuadrantNames())
        let list = WidgetList(job)

        #expect(list.rows == [
            .header("URGENT/IMPORTANT"),
            .item(id: call.uuid, title: "Call", depth: 0),
            .header("NOT URGENT/IMPORTANT"),
            .item(id: trip.uuid, title: "Plan trip", depth: 0),
            .item(id: book.uuid, title: "Book hotel", depth: 1),
        ])
    }

    // MARK: - Fit to the widget size

    /// DO: a / PLAN: b, c — five rows.
    let five = WidgetList(rows: [
        .header("DO"), .item(id: nil, title: "a", depth: 0),
        .header("PLAN"), .item(id: nil, title: "b", depth: 0), .item(id: nil, title: "c", depth: 1),
    ])

    @Test func allRowsFitWithNoMoreLine() {
        let fit = five.fitting(lines: 5)
        #expect(fit.rows == five.rows)
        #expect(fit.hiddenItems == 0)
    }

    @Test func cutListKeepsOneLineForMoreAndCountsHiddenItems() {
        // Four lines: three rows and "+ N more". The third row is a heading with no items
        // under it, so it goes too.
        let fit = five.fitting(lines: 4)
        #expect(fit.rows == [.header("DO"), .item(id: nil, title: "a", depth: 0)])
        #expect(fit.hiddenItems == 2)
    }

    @Test func cutInsideASectionKeepsItsHeading() {
        // Six rows in five lines: four rows and "+ 2 more".
        let cut = WidgetList(rows: five.rows + [.item(id: nil, title: "d", depth: 0)]).fitting(lines: 5)
        #expect(cut.rows == [
            .header("DO"), .item(id: nil, title: "a", depth: 0),
            .header("PLAN"), .item(id: nil, title: "b", depth: 0),
        ])
        #expect(cut.hiddenItems == 2)
    }

    @Test func noRoomShowsOnlyTheMoreLine() {
        let fit = five.fitting(lines: 1)
        #expect(fit.rows.isEmpty)
        #expect(fit.hiddenItems == 3)
    }
}
