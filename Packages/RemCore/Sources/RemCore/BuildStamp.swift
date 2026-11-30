import Foundation

/// Which build a copy of Rem.app or its widget is. `make app` sets the REM_BUILD_STAMP build
/// setting, and Xcode writes it into the Info.plist as `RemBuildStamp`. A copy with no stamp
/// (for example the CLI, or an older build) shows "unstamped".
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
