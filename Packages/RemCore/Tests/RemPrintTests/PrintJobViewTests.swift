import Foundation
import LabelKit
import RemCore
import SwiftData
import Testing
@testable import RemPrint

/// The print jobs for a view and for a selection, on an in-memory store.
@MainActor
struct PrintJobViewTests {
    let container: ModelContainer
    let repo: ItemRepository

    init() throws {
        container = try RemStore.makeContainer(.inMemory)
        repo = ItemRepository(container: container)
    }

    @discardableResult
    func add(_ title: String, _ quadrant: Quadrant, tags: [String] = [], under parent: Item? = nil,
             done: Bool = false) throws -> Item {
        let item = try repo.add(NewItem(title: title, quadrant: quadrant, tags: tags), parent: parent)
        item.isCompleted = done
        return item
    }

    @Test func allViewPrintsTheGridOfOpenItems() throws {
        try add("Call", .doFirst)
        try add("Plan trip", .plan)
        try add("Old", .plan, done: true)

        let job = try PrintJob.view(.all, repo: repo, names: QuadrantNames())

        #expect(job.lines() == [
            .header("URGENT/IMPORTANT"), .item("[ ] Call"), .blank,
            .header("NOT URGENT/IMPORTANT"), .item("[ ] Plan trip"),
        ])
    }

    @Test func quadrantViewPrintsOnlyThatQuadrant() throws {
        try add("Call", .doFirst)
        try add("Plan trip", .plan)

        let job = try PrintJob.view(.quadrant(.plan), repo: repo, names: QuadrantNames())

        #expect(job.lines() == [.header("NOT URGENT/IMPORTANT"), .item("[ ] Plan trip")])
    }

    @Test func tagViewPrintsOneSectionOfOpenTaggedItems() throws {
        try add("Mow", .plan, tags: ["home"])
        try add("Call", .doFirst)
        try add("Paint", .plan, tags: ["home"], done: true)

        let job = try PrintJob.view(.tag("home"), repo: repo, names: QuadrantNames())

        #expect(job.lines() == [.header("#home"), .item("[ ] Mow")])
    }

    @Test func selectionPrintsEachItemInOutlineOrderWithOpenSubItems() throws {
        let first = try add("Groceries", .plan)
        try add("Milk", .plan, under: first)
        try add("Bread", .plan, under: first, done: true)
        let second = try add("Call", .doFirst)

        let job = PrintJob.selection([second, first])

        #expect(job.lines() == [.header("Groceries"), .item("[ ] Milk"), .blank, .header("Call")])
    }
}
