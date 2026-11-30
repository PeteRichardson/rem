import RemCore
import RemPrint
import ServiceManagement
import SwiftUI
import WidgetKit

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
    @State private var widgetFontSize = WidgetFontSize.resolve(defaults: SharedDefaults.suite)

    var body: some View {
        Form {
            Section("Label Printer") {
                TextField("Host", text: $host, prompt: Text(PrinterSettings.fallback.host))
                TextField("Port", text: $port, prompt: Text(String(PrinterSettings.fallback.port)))
                Button("Save Printer") { savePrinter() }
            }
            QuadrantNamesSection()
            Section("Alerts") {
                DatePicker("All-day items alert at", selection: $alertTime, displayedComponents: .hourAndMinute)
                    .onChange(of: alertTime) { _, time in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                        SharedDefaults.suite.set((parts.hour ?? 9) * 60 + (parts.minute ?? 0),
                                                 forKey: SharedDefaults.allDayAlertKey)
                    }
            }
            Section("Widget") {
                Picker("Text size", selection: $widgetFontSize) {
                    ForEach(WidgetFontSize.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .onChange(of: widgetFontSize) { _, size in
                    size.save(to: SharedDefaults.suite)
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
            Section("General") {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in setLoginItem(on) }
                Picker("Inspector in new windows", selection: Binding(
                    get: { store.inspectorStart },
                    set: { store.setInspectorStart($0) })) {
                    ForEach(InspectorStart.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
            Section("Store") {
                LabeledContent("File") {
                    Text(store.storePath).textSelection(.enabled).font(.caption.monospaced())
                }
                LabeledContent("iCloud sync", value: store.syncsWithICloud ? "On" : "Off (test store)")
            }
            Section("Build") {
                buildRow("App", BuildStamp.main)
                if let widget = widgetBuild {
                    buildRow("Widget", widget)
                }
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

    /// The widget in this copy of Rem.app. The system can use the widget of another copy:
    /// `pluginkit -mAvvv -i com.peterichardson.rem.widget` shows which one.
    private var widgetBuild: BuildStamp? {
        Bundle.main.builtInPlugInsURL
            .flatMap { Bundle(url: $0.appendingPathComponent("RemWidget.appex")) }
            .map(BuildStamp.init(bundle:))
    }

    private func buildRow(_ label: String, _ build: BuildStamp) -> some View {
        LabeledContent(label) {
            Text(build.stamp).textSelection(.enabled).font(.caption.monospaced())
        }
        .help(build.path)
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

/// The user's quadrant texts. They are in the store, so they sync to all devices and the CLI.
/// A text field with no text shows the current value as its prompt; Return saves the text.
struct QuadrantNamesSection: View {
    @Environment(AppStore.self) private var store
    @State private var drafts: [Quadrant: [QuadrantText: String]] = [:]
    @State private var expanded: Set<Quadrant> = []

    var body: some View {
        Section {
            ForEach(Quadrant.allCases, id: \.self) { quadrant in
                header(quadrant)
                if expanded.contains(quadrant) {
                    ForEach(QuadrantText.allCases, id: \.self) { text in
                        field(quadrant, text)
                    }
                    Button("Reset to Defaults") {
                        store.resetQuadrantText(quadrant)
                        drafts[quadrant] = nil
                    }
                    .disabled(!QuadrantText.allCases.contains { store.names.isCustom(quadrant, $0) })
                }
            }
        } header: {
            Text("Quadrants")
        } footer: {
            Text("These names sync to all your devices and to rem. Press Return to save a change.")
        }
    }

    /// The row that opens and closes a quadrant. It is one button, not a DisclosureGroup, so
    /// that the focus ring goes around the full row and not only the disclosure triangle.
    /// (A custom DisclosureGroupStyle would put the fields in one Form row, not one row each.)
    private func header(_ quadrant: Quadrant) -> some View {
        let isOpen = expanded.contains(quadrant)
        return Button {
            withAnimation { expanded.formSymmetricDifference([quadrant]) }
        } label: {
            LabeledContent {
                Text(store.names.title(quadrant))
            } label: {
                Label {
                    Text(quadrant.defaultTitle)
                } icon: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }

    private func field(_ quadrant: Quadrant, _ text: QuadrantText) -> some View {
        HStack {
            TextField(text.label, text: Binding(
                get: { drafts[quadrant]?[text] ?? store.names.text(quadrant, text) },
                set: { drafts[quadrant, default: [:]][text] = $0 }))
            .onSubmit { save(quadrant, text) }
            if store.names.isCustom(quadrant, text) {
                Button {
                    store.resetQuadrantText(quadrant, text)
                    drafts[quadrant]?[text] = nil
                } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(.borderless)
                .help("Use the default: \(quadrant.defaultText(text))")
            }
        }
    }

    private func save(_ quadrant: Quadrant, _ text: QuadrantText) {
        guard let draft = drafts[quadrant]?[text], draft != store.names.text(quadrant, text) else { return }
        store.setQuadrantText(draft, quadrant, text)
        drafts[quadrant]?[text] = nil
    }
}

private extension InspectorStart {
    var label: String {
        switch self {
        case .hidden: "Hidden"
        case .shown: "Shown"
        case .lastState: "As last time"
        }
    }
}

private extension WidgetFontSize {
    var label: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }
}

private extension QuadrantText {
    var label: String {
        switch self {
        case .title: "Name"
        case .heading: "Heading"
        case .action: "Action"
        }
    }
}
