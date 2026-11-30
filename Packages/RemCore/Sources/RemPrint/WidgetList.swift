import Foundation
import RemCore

/// The sections of the desktop widgets: the sections of the printed label (`PrintJob`), so
/// the widgets and the label always show the same items, with the item IDs. Empty sections
/// are kept: the quadrant widget shows each cell, and when items are selected, each quadrant
/// heading is a place to move them to.
public struct WidgetList: Sendable, Equatable {
    public struct Section: Sendable, Equatable {
        public var title: String
        /// `nil` for a section that is not a quadrant (a tag, or a selected item).
        public var quadrant: Quadrant?
        /// The open items and their open sub-items, in label order.
        public var items: [OutlineItem]

        public init(title: String, quadrant: Quadrant?, items: [OutlineItem]) {
            self.title = title
            self.quadrant = quadrant
            self.items = items
        }
    }

    public var sections: [Section]

    public init(sections: [Section]) {
        self.sections = sections
    }

    public init(_ job: PrintJob) {
        switch job {
        case .sections(let sections):
            self.init(sections: sections.map {
                Section(title: $0.title, quadrant: $0.quadrant, items: LabelBuilder.outline($0.items))
            })
        case .items(let nodes):
            self.init(sections: nodes.map {
                Section(title: $0.title, quadrant: nil, items: LabelBuilder.outline($0.children))
            })
        }
    }

    public func section(_ quadrant: Quadrant) -> Section? {
        sections.first { $0.quadrant == quadrant }
    }

    public var isEmpty: Bool { sections.allSatisfy(\.items.isEmpty) }
}

extension WidgetList {
    /// The sections that fit in `lines` lines (a heading or an item is one line), and the
    /// number of items that do not.
    public struct Fit: Sendable, Equatable {
        public var sections: [Section]
        /// Shown as "+ N more". Zero when everything fits.
        public var hiddenItems: Int
    }

    /// When the sections do not all fit, the last line is kept for "+ N more", and a heading
    /// with none of its items shown is left out. With `emptySections`, the empty sections
    /// show as a heading only; else they are left out, as on the label.
    public func fitting(lines: Int, emptySections: Bool = false) -> Fit {
        let shown = emptySections ? sections : sections.filter { !$0.items.isEmpty }
        let total = shown.reduce(0) { $0 + 1 + $1.items.count }
        guard total > lines else { return Fit(sections: shown, hiddenItems: 0) }

        var room = max(lines - 1, 0)
        var kept: [Section] = []
        for section in shown {
            guard room > 0 else { break }
            var cut = section
            cut.items = Array(section.items.prefix(room - 1))
            if cut.items.isEmpty && !section.items.isEmpty { break }
            kept.append(cut)
            room -= 1 + cut.items.count
        }
        let hidden = shown.reduce(0) { $0 + $1.items.count } - kept.reduce(0) { $0 + $1.items.count }
        return Fit(sections: kept, hiddenItems: hidden)
    }
}

extension WidgetList.Section {
    /// The items that fit under the heading of a cell in `lines` lines, and the number
    /// that do not. When they do not all fit, the last line is kept for "+ N more".
    public func fitting(lines: Int) -> (items: [OutlineItem], hiddenItems: Int) {
        guard items.count > lines else { return (items, 0) }
        let shown = Array(items.prefix(max(lines - 1, 0)))
        return (shown, items.count - shown.count)
    }
}
