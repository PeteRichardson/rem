import RemCore
import RemPrint
import ServiceManagement
import SwiftUI

/// Settings in the App Group defaults, so that the CLI reads them too.
enum SharedDefaults {
    static let suite = UserDefaults(suiteName: StoreLocation.defaultAppGroup) ?? .standard
    /// The alert time for all-day items, in minutes after midnight (for alerts, later).
    static let allDayAlertKey = "allDayAlertMinutes"
    static let loginItemAskedKey = "loginItemRegistered"
}

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var host = ""
    @State private var port = ""
    @State private var alertTime = Date()
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Label Printer") {
                TextField("Host", text: $host, prompt: Text(PrinterSettings.fallback.host))
                TextField("Port", text: $port, prompt: Text(String(PrinterSettings.fallback.port)))
                Button("Save Printer") { savePrinter() }
            }
            Section("Alerts") {
                DatePicker("All-day items alert at", selection: $alertTime, displayedComponents: .hourAndMinute)
                    .onChange(of: alertTime) { _, time in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                        SharedDefaults.suite.set((parts.hour ?? 9) * 60 + (parts.minute ?? 0),
                                                 forKey: SharedDefaults.allDayAlertKey)
                    }
            }
            Section("General") {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in setLoginItem(on) }
            }
            Section("Store") {
                LabeledContent("File") {
                    Text(store.storePath).textSelection(.enabled).font(.caption.monospaced())
                }
                LabeledContent("iCloud sync", value: store.syncsWithICloud ? "On" : "Off (test store)")
            }
            Section("Command-Line Tool") {
                Text("To install `rem`, run this in Terminal:")
                Text("\(Bundle.main.bundlePath)/Contents/Helpers/rem install")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .onAppear(perform: load)
    }

    private func load() {
        let printer = PrinterSettings.resolve()
        host = printer.host
        port = String(printer.port)
        let minutes = SharedDefaults.suite.object(forKey: SharedDefaults.allDayAlertKey) as? Int ?? 9 * 60
        alertTime = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    private func savePrinter() {
        let host = host.trimmingCharacters(in: .whitespaces)
        guard let port = UInt16(port.isEmpty ? String(PrinterSettings.fallback.port) : port) else {
            store.message = AppMessage(title: "Cannot Save Printer", text: "The port must be a number from 1 to 65535.")
            return
        }
        PrinterSettings(host: host.isEmpty ? PrinterSettings.fallback.host : host, port: port).save(to: SharedDefaults.suite)
    }

    private func setLoginItem(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            store.message = AppMessage(title: "Cannot Change the Login Item", text: error.localizedDescription)
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

enum LoginItem {
    /// On the first launch from /Applications, Rem opens at login. The user can turn it off.
    static func registerOnFirstLaunch() {
        let defaults = SharedDefaults.suite
        guard !defaults.bool(forKey: SharedDefaults.loginItemAskedKey),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        defaults.set(true, forKey: SharedDefaults.loginItemAskedKey)
        try? SMAppService.mainApp.register()
    }
}
