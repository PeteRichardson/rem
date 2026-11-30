import RemCore
import RemPrint
import SwiftUI
import WidgetKit
import os

/// What both widgets show: the label sections, the select mode, and the last print result.
struct RemEntry: TimelineEntry {
    var date: Date
    var list: WidgetList
    var names = QuadrantNames()
    var selection = WidgetSelection()
    var status: String?
    var fontSize: WidgetFontSize = .fallback
    /// Shown in place of the list when the store cannot open.
    var error: String?
}

struct RemProvider: TimelineProvider {
    /// The app, the CLI (through the app) and CloudKit sync reload the widgets at once. This
    /// is only a fallback, for example for a CLI change while the app is not open.
    static let refresh: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> RemEntry {
        func item(_ title: String, _ depth: Int = 0) -> OutlineItem { OutlineItem(id: nil, title: title, depth: depth) }
        let items: [Quadrant: [OutlineItem]] = [
            .doFirst: [item("Call the bank")],
            .plan: [item("Plan the trip"), item("Book a hotel", 1)],
            .delegate: [item("Order the parts")],
        ]
        return RemEntry(date: .now, list: WidgetList(sections: Quadrant.allCases.map {
            .init(title: QuadrantNames().heading($0), quadrant: $0, items: items[$0] ?? [])
        }))
    }

    func getSnapshot(in context: Context, completion: @escaping (RemEntry) -> Void) {
        let now = Date.now
        completion(context.isPreview ? placeholder(in: context)
                                     : Self.load(at: now, status: PrintStatus.current(at: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RemEntry>) -> Void) {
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

    static func load(at date: Date, status printStatus: PrintStatus?) -> RemEntry {
        log.notice("Widget timeline from build \(BuildStamp.main.description, privacy: .public)")
        let status = printStatus?.text
        let fontSize = WidgetFontSize.resolve()
        do {
            let repo = try WidgetStore.repository()
            let names = try repo.quadrantNames()
            let list = WidgetList(try WidgetStore.printJob(repo, names: names))
            let shown = Set(list.sections.flatMap(\.items).compactMap(\.id))
            return RemEntry(date: date, list: list, names: names,
                            selection: WidgetSelection.current.keeping(shown), status: status,
                            fontSize: fontSize)
        } catch {
            return RemEntry(date: date, list: WidgetList(sections: []), status: status, fontSize: fontSize,
                            error: "Rem cannot open its store: \(error.localizedDescription)")
        }
    }
}

// MARK: - Shared views

extension EnvironmentValues {
    /// The text size from Rem Settings > Widget. Each widget view sets it from its entry.
    @Entry var widgetFontSize: WidgetFontSize = .fallback
}

extension WidgetFontSize {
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

/// The title bar. Normal: Select, New Item and Print. In select mode: the count, up and down,
/// the three ranks, and Done.
struct TitleBar: View {
    let entry: RemEntry
    @Environment(\.widgetFontSize) private var fontSize

    var body: some View {
        HStack(spacing: 6) {
            if entry.selection.isSelecting {
                selectTools
            } else {
                // A click here opens the app through `widgetURL`.
                Label("Rem", systemImage: "checklist").font(fontSize.titleFont.weight(.semibold))
                Spacer()
                if let status = entry.status {
                    Text(status).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Button(intent: SelectModeIntent(true)) { Image(systemName: "checkmark.circle") }
                    .help("Select items to move them or change their rank")
                Link(destination: RemLink.newItem(nil).url) { Image(systemName: "plus") }
                    .help("New item in Rem")
                Button(intent: PrintLabelIntent()) { Image(systemName: "printer") }
                    .help("Print the label")
            }
        }
        .buttonStyle(.plain)
        .padding(.bottom, 2)
    }

    @ViewBuilder private var selectTools: some View {
        let none = entry.selection.ids.isEmpty
        Text(none ? "Select items" : "\(entry.selection.ids.count) selected")
            .font(fontSize.titleFont.weight(.semibold))
            .lineLimit(1)
        Spacer()
        Group {
            Button(intent: MoveInQuadrantIntent(up: true)) { Image(systemName: "chevron.up") }
                .help("Move up")
            Button(intent: MoveInQuadrantIntent(up: false)) { Image(systemName: "chevron.down") }
                .help("Move down")
            ForEach(Rank.allCases, id: \.self) { rank in
                Button(intent: SetRankIntent(rank)) { Text(rank.letter).font(.caption.weight(.bold)) }
                    .help("Rank \(rank.title)")
            }
        }
        .disabled(none)
        Button(intent: SelectModeIntent(false)) { Text("Done").font(.caption.weight(.semibold)) }
    }
}

/// A section heading. In select mode, with items selected, a heading of a quadrant is a
/// button that moves the selected items there.
struct SectionHeading: View {
    let title: String
    let quadrant: Quadrant?
    let selection: WidgetSelection
    @Environment(\.widgetFontSize) private var fontSize

    var body: some View {
        if let quadrant, selection.isSelecting, !selection.ids.isEmpty {
            Button(intent: MoveToQuadrantIntent(quadrant)) {
                HStack(spacing: 3) {
                    text
                    Image(systemName: "arrow.down.to.line").font(.caption2)
                }
                .padding(.horizontal, 4)
                .background(.tint.opacity(0.2), in: RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(.plain)
            .help("Move the selected items here")
        } else {
            text
        }
    }

    private var text: some View {
        Text(title).font(fontSize.font.weight(.bold)).foregroundStyle(.secondary).lineLimit(1)
    }
}

/// An item row. Normal: a checkbox that completes the item, and the title, which opens the
/// item in the app. In select mode: a click on the row selects it or clears it.
struct ItemRowView: View {
    let item: OutlineItem
    let selection: WidgetSelection
    @Environment(\.widgetFontSize) private var fontSize

    var body: some View {
        Group {
            if let id = item.id, selection.isSelecting {
                let selected = selection.ids.contains(id)
                Button(intent: ToggleSelectedIntent(id: id)) {
                    HStack(spacing: 4) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        Text(item.title).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
            } else {
                // The placeholder rows have no ID: they show the same, with no actions.
                HStack(spacing: 4) {
                    Button(intent: CompleteItemIntent(id: item.id ?? UUID())) { Image(systemName: "square") }
                        .disabled(item.id == nil)
                        .help("Complete the item")
                    Link(destination: item.id.map { RemLink.item($0).url } ?? RemLink.app.url) {
                        Text(item.title).lineLimit(1).foregroundStyle(.primary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .font(fontSize.font)
        .padding(.leading, CGFloat(item.depth) * 14)
    }
}

/// "+ N more", when some items do not fit.
struct MoreLine: View {
    let hidden: Int
    @Environment(\.widgetFontSize) private var fontSize

    var body: some View {
        if hidden > 0 {
            Text("+ \(hidden) more").font(fontSize.font).foregroundStyle(.secondary)
        }
    }
}
