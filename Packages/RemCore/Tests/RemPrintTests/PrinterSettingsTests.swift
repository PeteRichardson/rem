import Foundation
import LabelKit
import Testing
@testable import RemPrint

struct PrinterSettingsTests {
    func freshDefaults() -> UserDefaults {
        let name = "rem.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func flagWinsOverEnvironmentAndDefaults() {
        let d = freshDefaults()
        PrinterSettings(host: "saved", port: 1).save(to: d)
        let s = PrinterSettings.resolve(host: "flag", port: 2,
                                        environment: ["LABELKIT_PRINTER_HOST": "env", "LABELKIT_PRINTER_PORT": "3"],
                                        defaults: d)
        #expect(s == PrinterSettings(host: "flag", port: 2))
    }

    @Test func environmentWinsOverDefaults() {
        let d = freshDefaults()
        PrinterSettings(host: "saved", port: 1).save(to: d)
        let s = PrinterSettings.resolve(environment: ["LABELKIT_PRINTER_HOST": "env", "LABELKIT_PRINTER_PORT": "3"],
                                        defaults: d)
        #expect(s == PrinterSettings(host: "env", port: 3))
    }

    @Test func savedSettingsThenLabelKitDefaults() {
        let d = freshDefaults()
        #expect(PrinterSettings.resolve(environment: [:], defaults: d)
                == PrinterSettings(host: PrinterDefaults.host, port: PrinterDefaults.port))
        PrinterSettings(host: "saved", port: 1).save(to: d)
        #expect(PrinterSettings.resolve(environment: [:], defaults: d) == PrinterSettings(host: "saved", port: 1))
    }
}
