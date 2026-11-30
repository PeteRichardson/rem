import RemCore
import RemPrint
import SwiftUI
import WidgetKit

/// The four quadrants as a 2×2 grid, as in the app and on `rem grid`: DO and PLAN at the
/// top, DELEGATE and ELIMINATE at the bottom.
struct QuadrantWidget: Widget {
    static let kind = "com.peterichardson.rem.quadrants"
    /// A String, not an interpolated literal: see `ListWidget.description`.
    static let description = "Your open items in the four quadrants. Select items, then click a quadrant to move them there. Build " + BuildStamp.main.stamp + "."

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: RemProvider()) { entry in
            QuadrantWidgetView(entry: entry)
        }
        .configurationDisplayName("Rem Quadrants")
        .description(Self.description)
        .supportedFamilies([.systemLarge, .systemExtraLarge])
    }
}

struct QuadrantWidgetView: View {
    let entry: RemEntry

    /// Approximately the item rows that fit in one cell, under its heading.
    private var lines: Int { entry.fontSize.quadrantLines }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TitleBar(entry: entry)
            if let error = entry.error {
                Text(error).font(entry.fontSize.font).foregroundStyle(.secondary)
            } else {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { cell(.doFirst); cell(.plan) }
                    GridRow { cell(.delegate); cell(.eliminate) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(RemLink.app.url)
        .environment(\.widgetFontSize, entry.fontSize)
    }

    private func cell(_ quadrant: Quadrant) -> some View {
        let fit = entry.list.section(quadrant)?.fitting(lines: lines) ?? (items: [], hiddenItems: 0)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                SectionHeading(title: entry.names.title(quadrant), quadrant: quadrant, selection: entry.selection)
                Spacer(minLength: 0)
                if !entry.selection.isSelecting {
                    Link(destination: RemLink.newItem(quadrant).url) {
                        Image(systemName: "plus").font(.caption)
                    }
                    .help("New item in this quadrant")
                }
            }
            ForEach(Array(fit.items.enumerated()), id: \.offset) { _, item in
                ItemRowView(item: item, selection: entry.selection)
            }
            MoreLine(hidden: fit.hiddenItems)
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}
