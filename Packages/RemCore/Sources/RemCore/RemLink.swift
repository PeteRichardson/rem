import Foundation

/// A `rem://` link into the Mac app, for example from the desktop widgets.
public enum RemLink: Sendable, Equatable {
    public static let scheme = "rem"

    /// `rem://open`: bring the main window to the front.
    case app
    /// `rem://item/<uuid>`: open the main window and select the item.
    case item(UUID)
    /// `rem://new` or `rem://new?quadrant=plan`: open the main window with a new item, ready
    /// to type its title (as New Item). With a quadrant, the new item goes in that quadrant.
    case newItem(Quadrant?)

    public var url: URL {
        switch self {
        case .app: URL(string: "\(Self.scheme)://open")!
        case .item(let id): URL(string: "\(Self.scheme)://item/\(id.uuidString)")!
        case .newItem(nil): URL(string: "\(Self.scheme)://new")!
        case .newItem(let quadrant?): URL(string: "\(Self.scheme)://new?quadrant=\(quadrant.rawValue)")!
        }
    }

    public init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch (url.host(), url.pathComponents.dropFirst().first) {
        case ("open", nil): self = .app
        case ("item", let text?):
            guard let id = UUID(uuidString: text) else { return nil }
            self = .item(id)
        case ("new", nil):
            let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "quadrant" }?.value
            guard let value else { self = .newItem(nil); return }
            guard let quadrant = Quadrant(rawValue: value) else { return nil }
            self = .newItem(quadrant)
        default: return nil
        }
    }
}
