import Foundation

/// The Eisenhower grid as box-drawing text, after `t`'s `EisenhowerConsoleView`:
///
///     ╭─ URGENT/IMPORTANT ──────┬─ NOT URGENT/IMPORTANT ──────╮
///     │    d09 2 Pay rent       │    03e 4 Trip (0/2)         │
///     │                         │    a11 4   Book flight      │
///     ├─ URGENT/NOT IMPORTANT ──┼─ NOT URGENT/NOT IMPORTANT ──┤
///     │                         │                             │
///     ╰─────────────────────────┴─────────────────────────────╯
public struct ConsoleGrid {
    public struct Row: Equatable, Sendable {
        public var isCompleted: Bool
        public var id: String
        public var digit: Int
        public var title: String
        /// Sub-item level: 0 for a top-level item. Each level indents the title by two spaces.
        public var depth: Int

        public init(isCompleted: Bool, id: String, digit: Int, title: String, depth: Int = 0) {
            self.isCompleted = isCompleted
            self.id = id
            self.digit = digit
            self.title = title
            self.depth = depth
        }

        /// The title with its indent.
        var indentedTitle: String { String(repeating: "  ", count: depth) + title }
    }

    public var quadrants: [Quadrant: [Row]]
    /// Terminal width.
    public var columns: Int
    /// ANSI 256 colors, as in `t`.
    public var color: Bool
    /// The box headings come from here.
    public var names: QuadrantNames

    public init(quadrants: [Quadrant: [Row]], columns: Int, color: Bool, names: QuadrantNames) {
        self.quadrants = quadrants
        self.columns = columns
        self.color = color
        self.names = names
    }

    public func render() -> [String] {
        let left = (quadrants[.doFirst] ?? []) + (quadrants[.delegate] ?? [])
        let right = (quadrants[.plan] ?? []) + (quadrants[.eliminate] ?? [])
        let idWidth = max(3, (left + right).map(\.id.count).max() ?? 3)

        // Cell = "✔  " + id + " " + digit + " " + title. Line = "│ " + cell + " │ " + cell + " │".
        let fixed = 3 + idWidth + 3
        func natural(_ rows: [Row], _ titles: [Quadrant]) -> Int {
            let longestTitle = rows.map(\.indentedTitle.count).max() ?? 0
            let longestHeading = titles.map { names.heading($0).count + 3 }.max() ?? 0
            return max(fixed + longestTitle, longestHeading, fixed + 8)
        }
        var leftWidth = natural(left, [.doFirst, .delegate])
        var rightWidth = natural(right, [.plan, .eliminate])
        let available = max(columns - 7, 2 * (fixed + 4))
        if leftWidth + rightWidth > available {
            // Too wide: each side gets half, and a side that needs less gives the rest to the other.
            let half = available / 2
            if leftWidth <= half { rightWidth = available - leftWidth }
            else if rightWidth <= available - half { leftWidth = available - rightWidth }
            else { leftWidth = half; rightWidth = available - half }
        }

        var lines: [String] = []
        lines.append(border("╭", "┬", "╮", .doFirst, .plan, leftWidth, rightWidth))
        lines += body(quadrants[.doFirst] ?? [], quadrants[.plan] ?? [], leftWidth, rightWidth, idWidth)
        lines.append(border("├", "┼", "┤", .delegate, .eliminate, leftWidth, rightWidth))
        lines += body(quadrants[.delegate] ?? [], quadrants[.eliminate] ?? [], leftWidth, rightWidth, idWidth)
        lines.append("╰" + String(repeating: "─", count: leftWidth + 2) + "┴"
                     + String(repeating: "─", count: rightWidth + 2) + "╯")
        return lines
    }

    private func border(_ start: String, _ middle: String, _ end: String, _ leftQuadrant: Quadrant,
                        _ rightQuadrant: Quadrant, _ leftWidth: Int, _ rightWidth: Int) -> String {
        func segment(_ heading: String, _ width: Int) -> String {
            // "─ " + title + " " must fit in width + 2.
            var title = heading
            if title.count > width - 1 { title = String(title.prefix(max(0, width - 2))) + "…" }
            let text = "─ " + (color ? "\u{1B}[1m\(title)\u{1B}[m" : title) + " "
            return text + String(repeating: "─", count: max(0, width + 2 - title.count - 3))
        }
        return start + segment(names.heading(leftQuadrant), leftWidth) + middle + segment(names.heading(rightQuadrant), rightWidth) + end
    }

    private func body(_ left: [Row], _ right: [Row], _ leftWidth: Int, _ rightWidth: Int, _ idWidth: Int) -> [String] {
        (0..<max(left.count, right.count, 1)).map { index in
            let l = index < left.count ? cell(left[index], leftWidth, idWidth) : String(repeating: " ", count: leftWidth)
            let r = index < right.count ? cell(right[index], rightWidth, idWidth) : String(repeating: " ", count: rightWidth)
            return "│ \(l) │ \(r) │"
        }
    }

    private func cell(_ row: Row, _ width: Int, _ idWidth: Int) -> String {
        let titleWidth = width - (3 + idWidth + 3)
        var title = row.indentedTitle
        if title.count > titleWidth { title = String(title.prefix(max(0, titleWidth - 1))) + "…" }
        title += String(repeating: " ", count: max(0, titleWidth - title.count))
        let id = row.id.padding(toLength: idWidth, withPad: " ", startingAt: 0)
        let check = row.isCompleted ? "✔" : " "
        guard color else { return "\(check)  \(id) \(row.digit) \(title)" }
        let paint = { (code: Int, text: String) in "\u{1B}[38;5;\(code)m\(text)\u{1B}[m" }
        return "\(row.isCompleted ? paint(120, check) : check)  \(paint(210, id)) \(row.digit) "
            + paint(row.isCompleted ? 238 : 255, title)
    }
}

public extension ConsoleGrid.Row {
    init(_ item: Item, id: String, depth: Int = 0) {
        self.init(isCompleted: item.isCompleted, id: id, digit: item.tPriority.rawValue,
                  title: item.title + Self.childSuffix(item), depth: depth)
    }

    /// A row for `item`, then rows for its sub-items (from `children`), depth first.
    static func tree(_ item: Item, depth: Int = 0, children: (Item) -> [Item],
                     id: (Item) -> String) -> [ConsoleGrid.Row] {
        [ConsoleGrid.Row(item, id: id(item), depth: depth)]
            + children(item).flatMap { tree($0, depth: depth + 1, children: children, id: id) }
    }

    /// " (1/3)" = 1 of 3 sub-items done. Empty when there are no sub-items.
    private static func childSuffix(_ item: Item) -> String {
        let children = item.children ?? []
        guard !children.isEmpty else { return "" }
        return " (\(children.filter(\.isCompleted).count)/\(children.count))"
    }
}
