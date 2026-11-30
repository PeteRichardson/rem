import RemCore
import RemPrint
import SwiftUI
import WidgetKit
import os

/// The to-do list in the format of the printed label: a heading for each quadrant, then a
/// checkbox line for each open item, with sub-items indented.
struct ListWidget: Widget {
    static let kind = "com.peterichardson.rem.list"
    /// The stamp shows in the widget gallery, so that you can see which copy you add. It is a
    /// String, not an interpolated literal: WidgetKit stops the extension ("Formatted text for
    /// `description` is not supported") for a description with format arguments.
    static let description = "Your open items, as on the printed label. Build " + BuildStamp.main.stamp + "."

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ListProvider()) { entry in
            ListWidgetView(entry: entry)
        }
        .configurationDisplayName("Rem List")
        .description(Self.description)
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct ListEntry: TimelineEntry {
    var date: Date
    var list: WidgetList
    var status: String?
    var fontSize: WidgetFontSize = .fallback
    /// Shown in place of the list when the store cannot open.
    var error: String?
}

struct ListProvider: TimelineProvider {
    /// The app, the CLI (through the app) and CloudKit sync reload the widget at once. This
    /// is only a fallback, for example for a CLI change while the app is not open.
    static let refresh: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> ListEntry {
        ListEntry(date: .now, list: WidgetList(rows: [
            .header("URGENT/IMPORTANT"),
            .item(id: nil, title: "Call the bank", depth: 0),
            .header("NOT URGENT/IMPORTANT"),
            .item(id: nil, title: "Plan the trip", depth: 0),
            .item(id: nil, title: "Book a hotel", depth: 1),
        ]))
    }

    func getSnapshot(in context: Context, completion: @escaping (ListEntry) -> Void) {
        let now = Date.now
        completion(context.isPreview ? placeholder(in: context)
                                     : Self.load(at: now, status: PrintStatus.current(at: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ListEntry>) -> Void) {
        let now = Date.now
        let status = PrintStatus.current(at: now)
        var entries = [Self.load(at: now, status: status)]
        // A second entry removes the print status when it expires.
        if let status {
            var cleared = entries[0]
            cleared.date = status.expires
            cleared.status = nil
            entries.append(cleared)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(Self.refresh))))
    }

    /// See it with `log stream --predicate 'subsystem == "com.peterichardson.rem"'`.
    static let log = Logger(subsystem: "com.peterichardson.rem", category: "widget")

    static func load(at date: Date, status printStatus: PrintStatus?) -> ListEntry {
        log.notice("Widget timeline from build \(BuildStamp.main.description, privacy: .public)")
        let status = printStatus?.text
        let fontSize = WidgetFontSize.resolve()
        do {
            let job = try WidgetStore.printJob(try WidgetStore.repository())
            return ListEntry(date: date, list: WidgetList(job), status: status, fontSize: fontSize)
        } catch {
            return ListEntry(date: date, list: WidgetList(rows: []), status: status, fontSize: fontSize,
                             error: "Rem cannot open its store: \(error.localizedDescription)")
        }
    }
}

struct ListWidgetView: View {
    let entry: ListEntry
    @Environment(\.widgetFamily) private var family

    private var lines: Int { entry.fontSize.lines(tall: family != .systemMedium) }
    private var font: Font { entry.fontSize.font }

    var body: some View {
        let fit = entry.list.fitting(lines: lines)
        VStack(alignment: .leading, spacing: 2) {
            titleBar
            if let error = entry.error {
                Text(error).font(font).foregroundStyle(.secondary)
            } else if entry.list.rows.isEmpty {
                Text("Nothing to do.").font(font).foregroundStyle(.secondary)
            }
            ForEach(Array(fit.rows.enumerated()), id: \.offset) { _, row in
                RowView(row: row, font: font)
            }
            if fit.hiddenItems > 0 {
                Text("+ \(fit.hiddenItems) more").font(font).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(RemLink.app.url)
    }

    private var titleBar: some View {
        HStack(spacing: 6) {
            // A click here opens the app through `widgetURL`.
            Label("Rem", systemImage: "checklist").font(entry.fontSize.titleFont.weight(.semibold))
            Spacer()
            if let status = entry.status {
                Text(status).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Button(intent: PrintLabelIntent()) {
                Image(systemName: "printer")
            }
            .buttonStyle(.plain)
            .help("Print the label")
        }
        .padding(.bottom, 2)
    }
}

private struct RowView: View {
    let row: WidgetList.Row
    let font: Font

    var body: some View {
        switch row {
        case .header(let title):
            Text(title)
                .font(font.weight(.bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.top, 2)
        case .item(let id, let title, let depth):
            // The placeholder rows have no ID: they show the same, with no actions.
            HStack(spacing: 4) {
                Button(intent: CompleteItemIntent(id: id ?? UUID())) {
                    Image(systemName: "square")
                }
                .buttonStyle(.plain)
                .disabled(id == nil)
                .help("Complete the item")
                Link(destination: id.map { RemLink.item($0).url } ?? RemLink.app.url) {
                    Text(title).lineLimit(1).foregroundStyle(.primary)
                }
            }
            .font(font)
            .padding(.leading, CGFloat(depth) * 14)
        }
    }
}

private extension WidgetFontSize {
    /// The text of the rows. `small` is the size of the first widget.
    var font: Font {
        switch self {
        case .small: .caption
        case .medium: .callout
        case .large: .body
        }
    }

    var titleFont: Font {
        switch self {
        case .small: .subheadline
        case .medium, .large: .headline
        }
    }
}
