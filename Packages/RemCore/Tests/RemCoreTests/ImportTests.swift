import Foundation
import Testing
@testable import RemCore

struct ImportTests {
    @Test func mapsPriorityThroughTheTTable() throws {
        let f = try Fixture()
        let due = Date(timeIntervalSince1970: 1_900_000_000)
        let report = try f.repo.importReminders([
            ImportedReminder(externalID: "a", title: "Do it", priority: 1),
            ImportedReminder(externalID: "b", title: "Plan it", notes: "n", dueDate: due, dueHasTime: true, priority: 6),
            ImportedReminder(externalID: "c", title: "No prio", priority: 0),
            ImportedReminder(externalID: "d", title: "  ", priority: 2),
        ])
        #expect(report.added.map(\.priority) == [.uih, .nuil, .nuni])
        #expect(report.empty == 1)

        let items = try f.repo.allItems()
        let plan = try #require(items.first { $0.title == "Plan it" })
        #expect(plan.quadrant == .plan && plan.rank == .low)
        #expect(plan.notes == "n" && plan.dueDate == due && plan.dueHasTime)
        #expect(plan.importedFrom == "b")
    }

    @Test func secondRunSkipsImportedReminders() throws {
        let f = try Fixture()
        let source = [ImportedReminder(externalID: "a", title: "One"),
                      ImportedReminder(externalID: "a", title: "One again")]
        let first = try f.repo.importReminders(source)
        #expect(first.added.count == 1 && first.skipped == 1)
        let second = try f.repo.importReminders(source)
        #expect(second.added.isEmpty && second.skipped == 2)
        #expect(try f.repo.allItems().count == 1)
    }

    @Test func dryRunWritesNothing() throws {
        let f = try Fixture()
        let report = try f.repo.importReminders([ImportedReminder(externalID: "a", title: "One")], dryRun: true)
        #expect(report.added.count == 1)
        #expect(try f.repo.allItems().isEmpty)
    }

    @Test func listAsTag() throws {
        let f = try Fixture()
        _ = try f.repo.importReminders([ImportedReminder(externalID: "a", title: "One", listName: "Home Stuff")],
                                       listAsTag: true)
        #expect(try f.repo.allItems().first?.tagNames == ["home-stuff"])
    }
}
