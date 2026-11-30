import RemCore
import RemPrint
import SwiftUI
import WidgetKit

/// The to-do list in the format of the printed label: a heading for each quadrant, then a
/// checkbox line for each open item, with sub-items indented.
struct ListWidget: Widget {
    static let kind = "com.peterichardson.rem.list"
    /// The stamp shows in the widget gallery, so that you can see which copy you add. It is a
    /// String, not an interpolated literal: WidgetKit stops the extension ("Formatted text for
    /// `description` is not supported") for a description with format arguments.
    static let description = "Your open items, as on the printed label. Build " + BuildStamp.main.stamp + "."

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: RemProvider()) { entry in
            ListWidgetView(entry: entry)
        }
        .configurationDisplayName("Rem List")
        .description(Self.description)
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct ListWidgetView: View {
    let entry: RemEntry
    @Environment(\.widgetFamily) private var family

    private var lines: Int { entry.fontSize.lines(tall: family != .systemMedium) }
    private var font: Font { entry.fontSize.font }

    var body: some View {
        // In select mode every quadrant heading shows, as a place to move items to.
        let fit = entry.list.fitting(lines: lines, emptySections: entry.selection.isSelecting)
        VStack(alignment: .leading, spacing: 2) {
            TitleBar(entry: entry)
            if let error = entry.error {
                Text(error).font(font).foregroundStyle(.secondary)
            } else if entry.list.isEmpty && !entry.selection.isSelecting {
                Text("Nothing to do.").font(font).foregroundStyle(.secondary)
            }
            ForEach(Array(fit.sections.enumerated()), id: \.offset) { _, section in
                SectionHeading(title: section.title, quadrant: section.quadrant, selection: entry.selection)
                    .padding(.top, 2)
                ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                    ItemRowView(item: item, selection: entry.selection)
                }
            }
            MoreLine(hidden: fit.hiddenItems)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(RemLink.app.url)
        .environment(\.widgetFontSize, entry.fontSize)
    }
}
