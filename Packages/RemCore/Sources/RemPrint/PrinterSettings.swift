import Foundation
import LabelKit
import RemCore

/// The ZD620 network address. Order: command-line flag, then environment variable
/// (`LABELKIT_PRINTER_HOST` / `LABELKIT_PRINTER_PORT`, as LabelKit's examples), then the
/// app's Settings (shared defaults in the App Group), then `PrinterDefaults`.
public struct PrinterSettings: Sendable, Equatable {
    public static let hostKey = "printerHost"
    public static let portKey = "printerPort"

    public var host: String
    public var port: UInt16

    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }

    public static func resolve(host flagHost: String? = nil, port flagPort: UInt16? = nil,
                               environment: [String: String] = ProcessInfo.processInfo.environment,
                               defaults: UserDefaults? = UserDefaults(suiteName: StoreLocation.defaultAppGroup))
        -> PrinterSettings {
        let host = flagHost
            ?? environment["LABELKIT_PRINTER_HOST"].flatMap { $0.isEmpty ? nil : $0 }
            ?? defaults?.string(forKey: hostKey).flatMap { $0.isEmpty ? nil : $0 }
            ?? PrinterDefaults.host
        let port = flagPort
            ?? environment["LABELKIT_PRINTER_PORT"].flatMap(UInt16.init)
            ?? defaults.flatMap { d in d.object(forKey: portKey) == nil ? nil : UInt16(exactly: d.integer(forKey: portKey)) }
            ?? PrinterDefaults.port
        return PrinterSettings(host: host, port: port)
    }

    /// The address when nothing is set (LabelKit's `PrinterDefaults`).
    public static var fallback: PrinterSettings { PrinterSettings(host: PrinterDefaults.host, port: PrinterDefaults.port) }

    public func save(to defaults: UserDefaults) {
        defaults.set(host, forKey: Self.hostKey)
        defaults.set(Int(port), forKey: Self.portKey)
    }
}
