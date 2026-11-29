import Foundation
import LabelKit
import RemCore

/// A plain copy of an item and its open sub-items, so that labels can be built (and
/// tested) with no store.
public struct LabelNode: Sendable, Equatable {
    public var title: String
    public var children: [LabelNode]

    public init(title: String, children: [LabelNode] = []) {
        self.title = title
        self.children = children
    }

    /// Copies `item` and its open sub-items, in manual order.
    public init(_ item: Item) {
        self.init(title: item.title,
                  children: item.sortedChildren.filter { !$0.isCompleted }.map(LabelNode.init))
    }
}

/// Makes ZD620 list labels from items, with LabelKit's `ListLayout`
/// (the same layout as LabelKit's `Examples/ReminderList`).
public struct LabelBuilder {
    /// Text in front of an open item. Font 0 on the ZD620 has no box glyph.
    public static let checkbox = "[ ] "
    /// Indent for each sub-item level. No-break spaces (U+00A0): in a `^FB` block the
    /// printer drops leading ASCII spaces, so sub-items lost their indent.
    public static let indent = String(repeating: "\u{00A0}", count: 4)

    public var layout: ListLayout
    public var environment: ZPLEnvironment

    public init(layout: ListLayout = ListLayout(itemIndent: 80),
                environment: ZPLEnvironment = ZPLEnvironment(stock: Stock.Preset.label4x,
                                                             device: Device.Preset.ZD620)) {
        self.layout = layout
        self.environment = environment
    }

    /// Each item is a heading, with its open sub-items as checkbox lines under it.
    public func lines(forItems items: [LabelNode]) -> [ListLine] {
        var lines: [ListLine] = []
        for (index, item) in items.enumerated() {
            if index > 0 { lines.append(.blank) }
            lines.append(.header(item.title))
            lines += checklist(item.children, depth: 0)
        }
        return lines
    }

    /// One heading for each section (for example a quadrant or a tag), with its items
    /// and their sub-items as checkbox lines. Empty sections are left out.
    public func lines(forSections sections: [(title: String, items: [LabelNode])]) -> [ListLine] {
        var lines: [ListLine] = []
        for section in sections where !section.items.isEmpty {
            if !lines.isEmpty { lines.append(.blank) }
            lines.append(.header(section.title))
            lines += checklist(section.items, depth: 0)
        }
        return lines
    }

    public func label(_ lines: [ListLine]) -> ZPLLabel {
        layout.makeLabel(lines, environment: environment)
    }

    private func checklist(_ nodes: [LabelNode], depth: Int) -> [ListLine] {
        nodes.flatMap { node in
            [ListLine.item(String(repeating: Self.indent, count: depth) + Self.checkbox + node.title)]
                + checklist(node.children, depth: depth + 1)
        }
    }
}
