import Foundation
import RemCore

/// The text size of the desktop widget. The user sets it in the app's Settings; it is in the
/// App Group defaults, so that the widget extension reads it. It is not synced: each Mac
/// can have a different size.
public enum WidgetFontSize: String, CaseIterable, Sendable {
    case small, medium, large

    public static let key = "widgetFontSize"
    /// One step larger than the first widget, which used `small`.
    public static let fallback = WidgetFontSize.medium

    public static func resolve(defaults: UserDefaults? = UserDefaults(suiteName: StoreLocation.defaultAppGroup))
        -> WidgetFontSize {
        defaults?.string(forKey: key).flatMap(WidgetFontSize.init(rawValue:)) ?? fallback
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.key)
    }

    /// Approximately the rows that fit under the title bar. A larger text shows fewer rows.
    /// - Parameter tall: true for the large and extra-large widgets, false for the medium widget.
    public func lines(tall: Bool) -> Int {
        switch self {
        case .small: tall ? 17 : 6
        case .medium: tall ? 15 : 5
        case .large: tall ? 14 : 5
        }
    }

    /// Approximately the item rows that fit in one cell of the quadrant widget.
    public var quadrantLines: Int {
        switch self {
        case .small: 7
        case .medium: 6
        case .large: 5
        }
    }
}
