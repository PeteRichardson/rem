import Foundation
import RemCore

/// The rows of the desktop widget: the outline of the printed label (`PrintJob.rows`), so
/// the widget and the label always show the same items, with the item IDs.
public struct WidgetList: Sendable, Equatable {
    public typealias Row = OutlineRow

    public var rows: [Row]

    public init(rows: [Row]) {
        self.rows = rows
    }

    public init(_ job: PrintJob) {
        self.init(rows: job.rows)
    }
}

extension WidgetList {
    /// The rows that fit in `lines` lines, and the number of items that do not.
    public struct Fit: Sendable, Equatable {
        public var rows: [Row]
        /// Shown as "+ N more". Zero when every row fits.
        public var hiddenItems: Int
    }

    /// When the rows do not all fit, the last line is kept for "+ N more", and a heading
    /// with none of its items shown is left out.
    public func fitting(lines: Int) -> Fit {
        guard rows.count > lines else { return Fit(rows: rows, hiddenItems: 0) }
        var shown = Array(rows.prefix(max(lines - 1, 0)))
        while case .header = shown.last { shown.removeLast() }
        let hidden = rows.dropFirst(shown.count).filter { if case .item = $0 { true } else { false } }.count
        return Fit(rows: shown, hiddenItems: hidden)
    }
}
