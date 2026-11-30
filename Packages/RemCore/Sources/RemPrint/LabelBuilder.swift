import Foundation
import LabelKit
import RemCore

/// A plain copy of an item and its open sub-items, so that labels can be built (and
/// tested) with no store.
public struct LabelNode: Sendable, Equatable {
    /// The item's `uuid`, so that the widget can complete or open it. `nil` in tests.
    public var id: UUID?
    public var title: String
    public var children: [LabelNode]

    public init(title: String, id: UUID? = nil, children: [LabelNode] = []) {
        self.id = id
        self.title = title
        self.children = children
    }

    /// Copies `item` and its open sub-items, in manual order.
    public init(_ item: Item) {
        self.init(title: item.title, id: item.uuid,
                  children: item.sortedChildren.filter { !$0.isCompleted }.map(LabelNode.init))
    }
}

/// An open item of a label outline, at its sub-item depth.
public struct OutlineItem: Sendable, Equatable {
    /// `LabelNode.id`.
    public var id: UUID?
    public var title: String
    public var depth: Int

    public init(id: UUID?, title: String, depth: Int) {
        self.id = id
        self.title = title
        self.depth = depth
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
        lines(items.map { ($0.title, Self.outline($0.children)) })
    }

    /// One heading for each section (for example a quadrant or a tag), with its items
    /// and their sub-items as checkbox lines. Empty sections are left out.
    public func lines(forSections sections: [(title: String, items: [LabelNode])]) -> [ListLine] {
        lines(sections.filter { !$0.items.isEmpty }.map { ($0.title, Self.outline($0.items)) })
    }

    public func label(_ lines: [ListLine]) -> ZPLLabel {
        layout.makeLabel(lines, environment: environment)
    }

    /// A blank line between the blocks, and a checkbox and indent for each item.
    private func lines(_ blocks: [(heading: String, items: [OutlineItem])]) -> [ListLine] {
        blocks.enumerated().flatMap { index, block in
            (index > 0 ? [ListLine.blank] : []) + [.header(block.heading)]
                + block.items.map { .item(String(repeating: Self.indent, count: $0.depth) + Self.checkbox + $0.title) }
        }
    }

    /// The nodes and their sub-items, in label order.
    public static func outline(_ nodes: [LabelNode], depth: Int = 0) -> [OutlineItem] {
        nodes.flatMap { [OutlineItem(id: $0.id, title: $0.title, depth: depth)] + outline($0.children, depth: depth + 1) }
    }
}
