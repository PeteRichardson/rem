import Foundation

/// A `rem://` link into the Mac app, for example from the desktop widget.
public enum RemLink: Sendable, Equatable {
    public static let scheme = "rem"

    /// `rem://open`: bring the main window to the front.
    case app
    /// `rem://item/<uuid>`: open the main window and select the item.
    case item(UUID)

    public var url: URL {
        switch self {
        case .app: URL(string: "\(Self.scheme)://open")!
        case .item(let id): URL(string: "\(Self.scheme)://item/\(id.uuidString)")!
        }
    }

    public init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch (url.host(), url.pathComponents.dropFirst().first) {
        case ("open", nil): self = .app
        case ("item", let text?):
            guard let id = UUID(uuidString: text) else { return nil }
            self = .item(id)
        default: return nil
        }
    }
}
