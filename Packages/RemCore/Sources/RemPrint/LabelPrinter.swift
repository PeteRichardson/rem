import Foundation
import LabelKit
import RemCore

/// What to print: items (each one a heading, with its open sub-items) or sections (a
/// heading for each section, with its items). The apps make a job, and `LabelPrinter`
/// makes the label, so that the apps do not use LabelKit types.
public enum PrintJob: Sendable, Equatable {
    case items([LabelNode])
    case sections([Section])

    public struct Section: Sendable, Equatable {
        public var title: String
        public var items: [LabelNode]

        public init(title: String, items: [LabelNode]) {
            self.title = title
            self.items = items
        }
    }

    /// The grid, with one section for each quadrant and open items only (as `rem print`).
    /// The section titles are the headings from `names`.
    public static func grid(_ grid: [Quadrant: [Item]],
                            quadrants: [Quadrant] = Quadrant.allCases,
                            names: QuadrantNames) -> PrintJob {
        .sections(quadrants.map { Section(title: names.heading($0), items: open(grid[$0] ?? [])) })
    }

    /// The open items of a view of the app (as `rem print`, `--tag` and `--quadrant`).
    /// A tag view prints the tag's items under one heading. A quadrant view prints that
    /// quadrant. The other views print the grid.
    public static func view(_ filter: ItemFilter, repo: ItemRepository,
                            names: QuadrantNames) throws -> PrintJob {
        switch filter {
        case .quadrant(let quadrant):
            return .grid(try repo.grid(), quadrants: [quadrant], names: names)
        case .tag(let name):
            return .sections([Section(title: filter.title(names),
                                      items: open(try repo.forest { $0.tagNames.contains(name) }))])
        case .all, .today, .done:
            return .grid(try repo.grid(), names: names)
        }
    }

    /// The selected items in outline order, each one a heading with its open sub-items.
    public static func selection(_ items: [Item]) -> PrintJob {
        .items(items.sortedManually().map(LabelNode.init))
    }

    /// Open items only, each with its open sub-items.
    public static func open(_ items: [Item]) -> [LabelNode] {
        items.filter { !$0.isCompleted }.map(LabelNode.init)
    }

    /// The outline of the label, with no text format (for the desktop widget).
    public var rows: [OutlineRow] {
        switch self {
        case .items(let nodes): LabelBuilder.rows(forItems: nodes)
        case .sections(let sections): LabelBuilder.rows(forSections: sections.map { ($0.title, $0.items) })
        }
    }

    public func lines(_ builder: LabelBuilder = LabelBuilder()) -> [ListLine] {
        switch self {
        case .items(let nodes): builder.lines(forItems: nodes)
        case .sections(let sections): builder.lines(forSections: sections.map { ($0.title, $0.items) })
        }
    }
}

/// Prints label lines on the ZD620 over the network.
public enum LabelPrinter {
    public enum Failure: Error, LocalizedError {
        case nothingToPrint
        public var errorDescription: String? { "There is nothing to print." }
    }

    /// Sends `job` as one label. Returns the number of lines sent.
    @discardableResult
    public static func send(_ job: PrintJob, to printer: PrinterSettings) async throws -> Int {
        let builder = LabelBuilder()
        let lines = job.lines(builder)
        guard !lines.isEmpty else { throw Failure.nothingToPrint }
        let label = builder.label(lines)
        try await label.print(to: NetworkTarget(device: label.environment.options.device,
                                                host: printer.host, port: printer.port))
        return lines.count
    }
}
