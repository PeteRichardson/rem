import Foundation

/// Which build a copy of Rem.app or its widget is. `Scripts/stamp-build.sh` writes
/// `RemBuildStamp` into the built Info.plist. A copy with no stamp (for example the CLI, or a
/// build from before the script) shows "unstamped".
public struct BuildStamp: Sendable, Equatable, CustomStringConvertible {
    public static let key = "RemBuildStamp"

    /// The commit and build time, or "unstamped".
    public var stamp: String
    /// The path of the bundle, because two copies can have the same stamp.
    public var path: String

    public init(stamp: String, path: String) {
        self.stamp = stamp
        self.path = path
    }

    public init(bundle: Bundle) {
        self.init(info: bundle.infoDictionary ?? [:], path: bundle.bundlePath)
    }

    public init(info: [String: Any], path: String) {
        let stamp = (info[Self.key] as? String).flatMap { $0.isEmpty ? nil : $0 }
        self.init(stamp: stamp ?? "unstamped", path: path)
    }

    public static var main: BuildStamp { BuildStamp(bundle: .main) }

    public var description: String { "\(stamp) at \(path)" }
}
