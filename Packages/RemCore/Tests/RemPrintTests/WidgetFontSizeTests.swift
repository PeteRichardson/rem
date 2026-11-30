import Foundation
import Testing
@testable import RemPrint

struct WidgetFontSizeTests {
    func freshDefaults() -> UserDefaults {
        let name = "rem.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func noValueGivesTheFallback() {
        #expect(WidgetFontSize.resolve(defaults: freshDefaults()) == .medium)
        #expect(WidgetFontSize.resolve(defaults: nil) == .medium)
    }

    @Test func savedValueIsRead() {
        let d = freshDefaults()
        WidgetFontSize.large.save(to: d)
        #expect(WidgetFontSize.resolve(defaults: d) == .large)
    }

    @Test func unknownValueGivesTheFallback() {
        let d = freshDefaults()
        d.set("huge", forKey: WidgetFontSize.key)
        #expect(WidgetFontSize.resolve(defaults: d) == .medium)
    }

    @Test func largerTextShowsFewerLines() {
        for tall in [false, true] {
            let lines = WidgetFontSize.allCases.map { $0.lines(tall: tall) }
            #expect(lines == lines.sorted(by: >))
        }
        #expect(WidgetFontSize.medium.lines(tall: true) < WidgetFontSize.small.lines(tall: true))
        let cells = WidgetFontSize.allCases.map(\.quadrantLines)
        #expect(cells == cells.sorted(by: >))
        for size in WidgetFontSize.allCases {
            #expect(size.lines(tall: false) < size.lines(tall: true))
        }
    }
}
