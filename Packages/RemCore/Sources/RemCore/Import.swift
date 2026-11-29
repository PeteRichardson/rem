import Foundation

/// One open reminder, read from Reminders.app for the one-time import.
public struct ImportedReminder: Sendable, Equatable {
    /// EventKit `calendarItemExternalIdentifier`.
    public var externalID: String
    public var title: String
    public var notes: String
    public var dueDate: Date?
    public var dueHasTime: Bool
    /// Reminders priority 0–9. `t` keeps the quadrant here.
    public var priority: Int
    public var listName: String

    public init(externalID: String, title: String, notes: String = "", dueDate: Date? = nil,
                dueHasTime: Bool = false, priority: Int = 0, listName: String = "") {
        self.externalID = externalID
        self.title = title
        self.notes = notes
        self.dueDate = dueDate
        self.dueHasTime = dueHasTime
        self.priority = priority
        self.listName = listName
    }
}

public struct ImportReport: Sendable, Equatable {
    /// Reminders that were (or, in a dry run, would be) added, with their `t` level.
    public var added: [(title: String, priority: TPriority)]
    /// Reminders that were imported before (same external ID).
    public var skipped: Int
    /// Reminders with no title.
    public var empty: Int

    public static func == (lhs: ImportReport, rhs: ImportReport) -> Bool {
        lhs.skipped == rhs.skipped && lhs.empty == rhs.empty
            && lhs.added.map(\.title) == rhs.added.map(\.title)
            && lhs.added.map(\.priority) == rhs.added.map(\.priority)
    }
}

public extension ItemRepository {
    /// Adds each reminder as a top-level item. Priority 0–9 maps through `t`'s table to a
    /// quadrant and rank. A reminder that was imported before is skipped, so this is safe
    /// to run again.
    func importReminders(_ reminders: [ImportedReminder], listAsTag: Bool = false,
                         dryRun: Bool = false) throws -> ImportReport {
        let known = Set(try allItems().compactMap(\.importedFrom))
        var report = ImportReport(added: [], skipped: 0, empty: 0)
        var seen = known

        for reminder in reminders {
            let title = reminder.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty { report.empty += 1; continue }
            if seen.contains(reminder.externalID) { report.skipped += 1; continue }
            seen.insert(reminder.externalID)

            let level = TPriority(remindersPriority: reminder.priority)
            report.added.append((title, level))
            if dryRun { continue }

            let tags = listAsTag && !reminder.listName.isEmpty ? [reminder.listName] : []
            let item = try add(NewItem(title: title, notes: reminder.notes, quadrant: level.quadrant,
                                       rank: level.rank, tags: tags, dueDate: reminder.dueDate,
                                       dueHasTime: reminder.dueHasTime))
            item.importedFrom = reminder.externalID
        }
        if !dryRun { try context.save() }
        return report
    }
}
