/// How the inspector opens in a new window.
public enum InspectorStart: String, CaseIterable, Sendable {
    case hidden
    case shown
    /// As it was when the user last showed or hid it.
    case lastState

    /// `true` when a new window opens with the inspector shown. `lastShown` is the state
    /// when the user last showed or hid it.
    public func shownInNewWindow(lastShown: Bool) -> Bool {
        switch self {
        case .hidden: false
        case .shown: true
        case .lastState: lastShown
        }
    }
}
