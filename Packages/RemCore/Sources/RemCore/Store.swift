import Foundation
import SwiftData

/// Identifiers shared by the apps and the CLI.
public enum RemIdentifiers {
    public static let bundle = "com.peterichardson.rem"
    /// macOS App Group (team-prefixed). The iOS and watchOS group is `group.<bundle>`.
    public static let macAppGroup = "RFDDK5QUG8.com.peterichardson.rem.shared"
    public static let iOSAppGroup = "group.com.peterichardson.rem"
    public static let cloudKitContainer = "iCloud.com.peterichardson.rem"
}

/// Where the store file is, and if it syncs.
public enum StoreLocation: Sendable {
    /// For tests and previews.
    case inMemory
    /// A store file with no CloudKit (the CLI, and tests on disk).
    case file(URL)
    /// A store file that CloudKit mirrors to the private database (the apps).
    case cloudSynced(URL, containerIdentifier: String)

    /// Environment variable that points the CLI (or a debug app) at a different store file.
    public static let overrideVariable = "REM_STORE"

    /// The shared store file in the App Group container:
    /// `<group container>/Library/Application Support/Rem/rem.store`.
    public static func sharedStoreURL(appGroup: String = defaultAppGroup) -> URL {
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? fallbackContainer(appGroup: appGroup)
        return container.appending(path: "Library/Application Support/Rem/rem.store")
    }

    /// Where the store goes when the process has no App Group container. On the Mac, the group
    /// folder in the home folder (the CLI). On iOS, the app's own folder: the parent of
    /// `Library`, so that the path under it is the same as in a group container.
    private static func fallbackContainer(appGroup: String) -> URL {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Group Containers/\(appGroup)", directoryHint: .isDirectory)
        #else
        URL.libraryDirectory.deletingLastPathComponent()
        #endif
    }

    public static var defaultAppGroup: String {
        #if os(macOS)
        RemIdentifiers.macAppGroup
        #else
        RemIdentifiers.iOSAppGroup
        #endif
    }

    /// The CLI's store: `$REM_STORE` if set, else the shared store with no CloudKit.
    public static func forCLI(environment: [String: String] = ProcessInfo.processInfo.environment) -> StoreLocation {
        if let path = environment[overrideVariable], !path.isEmpty {
            return .file(URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
        }
        return .file(sharedStoreURL())
    }
}

public enum RemStore {
    /// Opens (and makes, if necessary) the store at `location`.
    public static func makeContainer(_ location: StoreLocation) throws -> ModelContainer {
        let configuration: ModelConfiguration
        switch location {
        case .inMemory:
            configuration = ModelConfiguration(schema: RemSchema.schema, isStoredInMemoryOnly: true,
                                               cloudKitDatabase: .none)
        case .file(let url):
            try makeParentDirectory(of: url)
            configuration = ModelConfiguration(schema: RemSchema.schema, url: url, cloudKitDatabase: .none)
        case .cloudSynced(let url, let containerIdentifier):
            try makeParentDirectory(of: url)
            configuration = ModelConfiguration(schema: RemSchema.schema, url: url,
                                               cloudKitDatabase: .private(containerIdentifier))
        }
        return try ModelContainer(for: RemSchema.schema, configurations: [configuration])
    }

    private static func makeParentDirectory(of url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
    }
}
