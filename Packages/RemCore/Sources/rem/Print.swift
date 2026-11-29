import ArgumentParser
import Foundation
import LabelKit
import RemCore
import RemPrint

struct PrintCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "print",
        abstract: "Print items on the ZD620 label printer.",
        discussion: """
        With item IDs: each item is a heading, with its open sub-items as checkboxes.
        With no IDs: the grid (one heading for each quadrant).
        Printer: --host/--port, else $LABELKIT_PRINTER_HOST/$LABELKIT_PRINTER_PORT, else the
        app's Settings, else \(PrinterDefaults.host):\(PrinterDefaults.port).
        """)

    @Argument(help: "Item IDs.") var ids: [String] = []
    @Option(help: "All items with this tag, under one heading.") var tag: String?
    @Option(help: "The items of one quadrant: do, plan, delegate or eliminate.") var quadrant: String?
    @Flag(help: "One heading for each tag.") var tags = false
    @Flag(help: "Show a preview in the terminal (iTerm2), do not print.") var preview = false
    @Flag(help: "Write the ZPL to stdout, do not print.") var zpl = false
    @Option(help: "Printer host.") var host: String?
    @Option(help: "Printer port.") var port: UInt16?

    func validate() throws {
        let selections = [!ids.isEmpty, tag != nil, quadrant != nil, tags].filter { $0 }.count
        if selections > 1 { throw ValidationError("Use item IDs, --tag, --quadrant or --tags: only one.") }
        if preview && zpl { throw ValidationError("Use --preview or --zpl, not both.") }
    }

    func run() async throws {
        let builder = LabelBuilder()
        let lines = try makeLines(builder)
        guard !lines.isEmpty else { throw ValidationError("There is nothing to print.") }
        let label = builder.label(lines)
        let device = label.environment.options.device

        if zpl {
            print(try label.zpl())
        } else if preview {
            // Labelary, not zpl2png: zpl2png does not do ^FB blocks (see LabelKit's ReminderList).
            try await label.preview(using: LabelaryRenderer.self, to: ITerm2Target(device: device),
                                    timeout: 2.0, fallbackHeightDots: 500)
        } else {
            let printer = PrinterSettings.resolve(host: host, port: port)
            try await label.print(to: NetworkTarget(device: device, host: printer.host, port: printer.port))
            print("Sent \(lines.count) line(s) to \(printer.host):\(printer.port).")
        }
    }

    private func makeLines(_ builder: LabelBuilder) throws -> [ListLine] {
        let session = try Session.open()
        let repo = session.repo
        let open: ([Item]) -> [LabelNode] = { $0.filter { !$0.isCompleted }.map(LabelNode.init) }

        if !ids.isEmpty {
            return builder.lines(forItems: try session.resolve(ids).map(LabelNode.init))
        }
        if let tag {
            let name = Tag.normalize(tag)
            let items = try repo.forest { $0.tagNames.contains(name) }
            return builder.lines(forSections: [(title: "#\(name)", items: open(items))])
        }
        if tags {
            let groups = try repo.tagGroups().map { group in
                (title: group.name.map { "#\($0)" } ?? "Untagged", items: open(group.items))
            }
            return builder.lines(forSections: groups)
        }
        let grid = try repo.grid()
        let quadrants: [Quadrant]
        if let quadrant {
            guard let q = Quadrant(argument: quadrant) else {
                throw ValidationError("'\(quadrant)' is not a quadrant. Use do, plan, delegate or eliminate.")
            }
            quadrants = [q]
        } else {
            quadrants = [.doFirst, .plan, .delegate, .eliminate]
        }
        return builder.lines(forSections: quadrants.map { (title: $0.heading, items: open(grid[$0] ?? [])) })
    }
}
