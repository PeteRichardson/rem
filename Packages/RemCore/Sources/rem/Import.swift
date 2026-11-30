import ArgumentParser
import EventKit
import Foundation
import RemCore

struct Import: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Copy your open reminders from Reminders.app (one time).",
        discussion: """
        Priority 0-9 sets the quadrant, as in `t`. Reminders that were imported before are skipped,
        so it is safe to run again. Sub-tasks and tags in Reminders.app are not visible to EventKit:
        they come in as flat items.
        """)

    @Option(help: "Only this Reminders list.") var list: String?
    @Flag(help: "Give each item a tag with the name of its Reminders list.") var listAsTag = false
    @Flag(help: "Show what will be imported, and change nothing.") var dryRun = false

    func run() async throws {
        let reminders = try await RemindersReader().openReminders(list: list)
        let session = try Session.open()
        let report = try session.repo.importReminders(reminders, listAsTag: listAsTag, dryRun: dryRun)
        for (title, priority) in report.added {
            print("\(dryRun ? "Will add" : "Added") \(priority.rawValue) \(session.names.title(priority.quadrant).padding(toLength: 9, withPad: " ", startingAt: 0)) \(title)")
        }
        print("\(report.added.count) \(dryRun ? "to add" : "added"), \(report.skipped) imported before, \(report.empty) with no title.")
    }
}

/// Reads open reminders through EventKit. Only `rem import` uses it.
@MainActor
final class RemindersReader {
    private let store = EKEventStore()

    func openReminders(list: String?) async throws -> [ImportedReminder] {
        guard try await store.requestFullAccessToReminders() else {
            throw CLIError("rem has no access to Reminders. Allow it in System Settings > Privacy & Security > Reminders.")
        }
        var calendars = store.calendars(for: .reminder)
        if let list {
            calendars = calendars.filter { $0.title.caseInsensitiveCompare(list) == .orderedSame }
            if calendars.isEmpty { throw CLIError("There is no Reminders list named '\(list)'.") }
        }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil,
                                                             calendars: calendars)
        return await withCheckedContinuation { continuation in
            // `@Sendable`: EventKit calls this on its own queue. A closure that is isolated to the
            // main actor (the default in this class) stops the process there with a trap.
            store.fetchReminders(matching: predicate) { @Sendable fetched in
                let calendar = Calendar.current
                let mapped = (fetched ?? []).map { reminder in
                    let components = reminder.dueDateComponents
                    return ImportedReminder(
                        externalID: reminder.calendarItemExternalIdentifier ?? reminder.calendarItemIdentifier,
                        title: reminder.title ?? "",
                        notes: reminder.notes ?? "",
                        dueDate: components.flatMap { calendar.date(from: $0) },
                        dueHasTime: components?.hour != nil,
                        priority: reminder.priority,
                        listName: reminder.calendar?.title ?? "")
                }
                continuation.resume(returning: mapped)
            }
        }
    }
}
