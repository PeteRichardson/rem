// swift-tools-version: 6.0
import Foundation
import PackageDescription

/// Absolute path of this package, so linker flags do not depend on the working directory.
let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path

let package = Package(
    name: "RemCore",
    platforms: [.macOS(.v15), .iOS(.v18), .watchOS(.v11)],
    products: [
        .library(name: "RemCore", targets: ["RemCore"]),
        .library(name: "RemPrint", targets: ["RemPrint"]),
        .executable(name: "rem", targets: ["rem"]),
    ],
    dependencies: [
        // LabelKit has no release tags yet, so it is pinned to a commit on main.
        .package(url: "https://github.com/PeteRichardson/LabelKit.git",
                 revision: "a60788ba5684652efddf0302943eefbf28f7bb03"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
    ],
    targets: [
        // Platform-neutral model and logic: used by the Mac, iPhone and Watch apps and the CLI.
        .target(name: "RemCore"),
        // Label printing on the ZD620 (macOS only, like LabelKit).
        .target(
            name: "RemPrint",
            dependencies: ["RemCore", .product(name: "LabelKit", package: "LabelKit")]
        ),
        .executableTarget(
            name: "rem",
            dependencies: [
                "RemCore", "RemPrint",
                .product(name: "LabelKit", package: "LabelKit"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            linkerSettings: [
                // EventKit (used only by `rem import`) needs a usage string in an embedded Info.plist.
                .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                              "-Xlinker", "__info_plist", "-Xlinker", "\(packageDir)/Support/rem-Info.plist"]),
            ]
        ),
        .testTarget(name: "RemCoreTests", dependencies: ["RemCore"]),
        .testTarget(name: "RemPrintTests", dependencies: ["RemPrint", "RemCore"]),
        .testTarget(name: "remTests", dependencies: ["rem", "RemCore"]),
    ]
)
