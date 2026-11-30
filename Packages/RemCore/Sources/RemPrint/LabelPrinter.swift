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
                            quadrants: [Quadrant] = [.doFirst, .plan, .delegate, .eliminate],
                            names: QuadrantNames) -> PrintJob {
        .sections(quadrants.map { quadrant in
            Section(title: names.heading(quadrant),
                    items: (grid[quadrant] ?? []).filter { !$0.isCompleted }.map(LabelNode.init))
        })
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
