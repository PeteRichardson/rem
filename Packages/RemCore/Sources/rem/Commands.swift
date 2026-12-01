import ArgumentParser
import Foundation
import RemCore
import SwiftData

struct Grid: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show the Eisenhower grid (the default command).")

    func run() throws {
        try Grid.render(try Session.open())
    }

    static func render(_ session: Session) throws {
        let grid = try session.repo.grid()
        var rows: [Quadrant: [ConsoleGrid.Row]] = [:]
        for (quadrant, items) in grid {
            // Sub-items go under their parent, in the parent's quadrant.
            rows[quadrant] = items.flatMap {
                ConsoleGrid.Row.tree($0, children: session.repo.visibleChildren, id: session.id)
            }
        }
        let lines = ConsoleGrid(quadrants: rows, columns: Terminal.columns, color: Terminal.useColor,
                                names: session.names).render()
        print(lines.joined(separator: "\n"))
    }
}

struct List: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show items as a tree.")

    @Option(help: "Only items with this tag.") var tag: String?
    @Option(help: "Only items in this quadrant: its name, or do, plan, delegate or eliminate.") var quadrant: String?
    @Option(help: "Only items due: overdue, today or week.") var due: String?
    @Flag(help: "One line for each matching item, with no sub-items.") var flat = false
    @Flag(help: "Also show items completed before today.") var done = false
    @Flag(help: "JSON output.") var json = false

    func run() throws {
        let session = try Session.open()
        let repo = session.repo
        let base = done ? try repo.allItems() : try repo.visibleItems()
        let baseSet = Set(base.map(\.persistentModelID))

        let quadrantFilter = try quadrant.map(session.quadrant)
        let tagFilter = tag.map(Tag.normalize)
        let dueFilter = try due.map(Self.dueFilter)
        let filtered = tagFilter != nil || quadrantFilter != nil || dueFilter != nil
        let matches = base.filter { item in
            if let tagFilter, !item.tagNames.contains(tagFilter) { return false }
            if let quadrantFilter, item.quadrant != quadrantFilter { return false }
            if let dueFilter, !dueFilter(item) { return false }
            return filtered || item.parent == nil
        }
        let matchSet = Set(matches.map(\.persistentModelID))
        let roots: [Item]
        if flat {
            roots = quadrantFilter == nil ? matches.sortedManually() : matches.sortedForQuadrant()
        } else {
            roots = matches.filter { item in
                var node = item.parent
                while let current = node {
                    if matchSet.contains(current.persistentModelID) { return false }
                    node = current.parent
                }
                return true
            }.sortedManually()
        }
        let children: (Item) -> [Item] = { item in
            flat ? [] : item.sortedChildren.filter { baseSet.contains($0.persistentModelID) }
        }

        if json {
            let nodes = roots.map { ItemJSON($0, session: session, children: children) }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            print(String(decoding: try encoder.encode(nodes), as: UTF8.self))
            return
        }
        if roots.isEmpty { print("No items."); return }
        let color = Terminal.useColor
        func show(_ item: Item, depth: Int) {
            print(String(repeating: "  ", count: depth) + Format.line(item, id: session.id(item), color: color))
            for child in children(item) { show(child, depth: depth + 1) }
        }
        roots.forEach { show($0, depth: 0) }
    }

    static func dueFilter(_ text: String) throws -> (Item) -> Bool {
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        switch text.lowercased() {
        case "overdue": return { Format.isOverdue($0, now: now) }
        case "today":
            let end = calendar.date(byAdding: .day, value: 1, to: startOfToday)!
            return { item in item.dueDate.map { $0 < end } ?? false }
        case "week":
            let end = calendar.date(byAdding: .day, value: 7, to: startOfToday)!
            return { item in item.dueDate.map { $0 < end } ?? false }
        default: throw ValidationError("'\(text)' is not a due filter. Use overdue, today or week.")
        }
    }
}

struct ItemJSON: Encodable {
    var id: String
    var uuid: UUID
    var title: String
    var notes: String
    var completed: Bool
    var completedAt: Date?
    var quadrant: String
    var rank: String
    var priority: String
    var tags: [String]
    var due: Date?
    var dueHasTime: Bool
    var children: [ItemJSON]

    init(_ item: Item, session: Session, children: (Item) -> [Item]) {
        id = session.id(item)
        uuid = item.uuid
        title = item.title
        notes = item.notes
        completed = item.isCompleted
        completedAt = item.completedAt
        quadrant = item.quadrant.rawValue
        rank = "\(item.rank)"
        priority = item.tPriority.name
        tags = item.tagNames
        due = item.dueDate
        dueHasTime = item.dueHasTime
        self.children = children(item).map { ItemJSON($0, session: session, children: children) }
    }
}

struct Add: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Add an item.",
        discussion: "Short form: rem <priority> <title>, for example: rem ui Call the bank")

    @Argument(help: "The title.") var title: [String]
    @Option(help: "Priority: a t name or digit, or a quadrant name with an optional + or - (default: the parent's quadrant, else uni: DELEGATE with normal rank).") var pri: String?
    @Option(help: "ID of the parent item.") var parent: String?
    @Option(help: "A tag. Use it again for more tags.") var tag: [String] = []
    @Option(help: "Due date: today, tomorrow, +3d, fri, 2026-12-01, with an optional HH:mm.") var due: String?
    @Option(help: "Notes.") var notes: String = ""
    @OptionGroup var after: GridAfter

    func run() throws {
        let session = try Session.open()
        let priority = try pri.map { try parsePriority($0, names: session.names) }
        let dueValue = try due.map(parseDue)
        let parentItem = try parent.map { try session.resolve([$0])[0] }
        // `rem ui Buy milk #home`: a word that starts with # is a tag.
        let split = TitleParser.split(title.joined(separator: " "))
        let item = try remCall {
            try session.repo.add(NewItem(title: split.title, notes: notes,
                                         quadrant: priority?.quadrant, rank: priority?.rank,
                                         tags: tag + split.tags, dueDate: dueValue?.date,
                                         dueHasTime: dueValue?.hasTime ?? false),
                                 parent: parentItem)
        }
        let refreshed = try session.refreshed()
        if after.showGrid {
            try after.showIfAsked(refreshed)
        } else {
            print("Added " + Format.line(item, id: refreshed.id(item), color: Terminal.useColor))
        }
    }
}

struct Edit: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Change the title, notes or due date of an item.")

    @Argument(help: "Item ID.") var id: String
    @Option(help: "New title.") var title: String?
    @Option(help: "New notes.") var notes: String?
    @Option(help: "New due date.") var due: String?
    @Flag(help: "Remove the due date.") var noDue = false

    func run() throws {
        let session = try Session.open()
        let item = try session.resolve([id])[0]
        if due != nil && noDue { throw ValidationError("Use --due or --no-due, not both.") }
        let dueValue = try due.map(parseDue)
        let dueChange: Date?? = noDue ? .some(nil) : dueValue.map { .some($0.date) }
        // `--title "Buy milk #home"` sets the title "Buy milk" and adds the tag.
        let split = title.map(TitleParser.split)
        try remCall {
            try session.repo.edit(item, title: split?.title, addingTags: split?.tags ?? [], notes: notes,
                                  dueDate: dueChange, dueHasTime: dueValue.map(\.hasTime))
        }
        print(Format.line(item, id: session.id(item), color: Terminal.useColor))
    }
}

struct Move: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Move an item under another item, to the top level, or before or after a sibling.")

    @Argument(help: "Item ID.") var id: String
    @Option(help: "Make it the last sub-item of this item.") var parent: String?
    @Flag(help: "Make it the last top-level item.") var top = false
    @Option(help: "Put it just before this item (same parent).") var before: String?
    @Option(help: "Put it just after this item (same parent).") var after: String?

    func run() throws {
        let given = [parent != nil, top, before != nil, after != nil].filter { $0 }.count
        guard given == 1 else { throw ValidationError("Use one of --parent, --top, --before or --after.") }
        let session = try Session.open()
        let item = try session.resolve([id])[0]
        let position: MovePosition
        if let parent { position = .under(try session.resolve([parent])[0]) }
        else if let before { position = .before(try session.resolve([before])[0]) }
        else if let after { position = .after(try session.resolve([after])[0]) }
        else { position = .under(nil) }
        try remCall { try session.repo.move(item, to: position) }
        let where_ = item.parent.map { "under \(session.id($0)) \($0.title)" } ?? "at the top level"
        print("Moved \(session.id(item)) \(item.title) \(where_).")
    }
}

struct Prio: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "pri",
        abstract: "Change the priority (quadrant and rank) of items.",
        discussion: "Short form: rem m <priority> <ID>…")

    @Argument(help: "Priority: a t name or digit, or a quadrant name (normal rank; add + or - for high or low).") var priority: String
    @Argument(help: "Item IDs.") var ids: [String]
    @OptionGroup var after: GridAfter

    func validate() throws {
        if ids.isEmpty { throw ValidationError("Give at least one item ID, for example: rem m ui a28") }
    }

    func run() throws {
        let session = try Session.open()
        let level = try parsePriority(priority, names: session.names)
        let items = try session.resolve(ids)
        try session.repo.setPriority(items, to: level)
        if after.showGrid { return try after.showIfAsked(session) }
        for item in items { print(Format.line(item, id: session.id(item), color: Terminal.useColor)) }
    }
}

struct TagCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tag",
        abstract: "Add or remove tags of an item.",
        discussion: "Example: rem tag 9d2 +home -work errands   (a word with no sign is added)")

    @Argument(help: "Item ID.") var id: String
    @Argument(parsing: .allUnrecognized, help: "+tag to add, -tag to remove.") var changes: [String] = []

    func run() throws {
        guard !changes.isEmpty else { throw ValidationError("Give at least one tag, for example: +home or -work") }
        let session = try Session.open()
        let item = try session.resolve([id])[0]
        let remove = changes.filter { $0.hasPrefix("-") }.map { String($0.dropFirst()) }
        let add = changes.filter { !$0.hasPrefix("-") }.map { $0.hasPrefix("+") ? String($0.dropFirst()) : $0 }
        try remCall { try session.repo.updateTags(item, add: add, remove: remove) }
        print(Format.line(item, id: session.id(item), color: Terminal.useColor))
    }
}

struct Tags: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show all tags, with the number of open items.")

    @Flag(help: "Show the items for each tag.") var items = false

    func run() throws {
        let session = try Session.open()
        if items {
            let color = Terminal.useColor
            for group in try session.repo.tagGroups() {
                print(group.name.map { "#\($0)" } ?? "(untagged)")
                for item in group.items { print("  " + Format.line(item, id: session.id(item), color: color)) }
            }
            return
        }
        let counts = try session.repo.tagCounts()
        if counts.isEmpty { print("No tags."); return }
        let width = counts.map(\.name.count).max() ?? 0
        for (name, count) in counts {
            print("#" + name.padding(toLength: width, withPad: " ", startingAt: 0) + "  \(count)")
        }
    }
}

struct Done: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Complete items.", discussion: "Short form: rem c <ID>…")

    @Argument(help: "Item IDs.") var ids: [String]
    @Flag(help: "Also complete the open sub-items.") var withChildren = false
    @OptionGroup var after: GridAfter

    func validate() throws {
        if ids.isEmpty { throw ValidationError("Give at least one item ID, for example: rem c a28") }
    }

    func run() throws {
        let session = try Session.open()
        let items = try session.resolve(ids)
        for item in items {
            try remCall { try session.repo.complete(item, withChildren: withChildren) }
        }
        if after.showGrid { return try after.showIfAsked(session) }
        for item in items { print("Completed \(session.id(item)) \(item.title)") }
    }
}

struct Undone: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Open completed items again.")

    @Argument(help: "Item IDs.") var ids: [String]

    func run() throws {
        let session = try Session.open()
        for item in try session.resolve(ids) {
            try session.repo.uncomplete(item)
            print("Opened \(session.id(item)) \(item.title)")
        }
    }
}

struct Delete: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Delete items and their sub-items.",
        discussion: "An item with sub-items needs a yes on the terminal, or --yes. Short form: rem d <ID>…")

    @Argument(help: "Item IDs.") var ids: [String]
    @Flag(name: .shortAndLong, help: "Do not ask.") var yes = false
    @OptionGroup var after: GridAfter

    func validate() throws {
        if ids.isEmpty { throw ValidationError("Give at least one item ID, for example: rem d a28") }
    }

    func run() throws {
        let session = try Session.open()
        let items = try session.resolve(ids)
        for item in items {
            let label = "\(session.id(item)) \(item.title)"
            let count = session.repo.descendants(of: item).count
            if count > 0 && !yes && !Terminal.confirm("Delete \(label) and its \(count) sub-item(s)?") {
                print("Kept \(label).")
                continue
            }
            try session.repo.delete(item)
            if !after.showGrid { print("Deleted \(label)" + (count > 0 ? " and \(count) sub-item(s)." : ".")) }
        }
        try after.showIfAsked(session)
    }
}

struct Install: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Link this rem binary into a folder on your PATH.")

    @Option(help: "Folder for the link.") var to: String = "~/.local/bin"

    func run() throws {
        let folder = URL(fileURLWithPath: (to as NSString).expandingTildeInPath, isDirectory: true)
        let source = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let link = folder.appending(path: "rem")
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        if (try? files.destinationOfSymbolicLink(atPath: link.path)) != nil {
            try files.removeItem(at: link)
        } else if files.fileExists(atPath: link.path) {
            throw ValidationError("\(link.path) exists and is not a link. Remove it first.")
        }
        try files.createSymbolicLink(at: link, withDestinationURL: source)
        print("Linked \(link.path) -> \(source.path)")
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        if !path.split(separator: ":").contains(where: { $0 == folder.path }) {
            print("Note: \(folder.path) is not on your PATH.")
        }
    }
}
