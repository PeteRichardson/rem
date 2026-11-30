import LabelKit
import RemCore
import Testing
@testable import RemPrint

struct LabelBuilderTests {
    let builder = LabelBuilder()
    let tree = LabelNode(title: "Groceries", children: [
        LabelNode(title: "Milk"),
        LabelNode(title: "Fruit", children: [LabelNode(title: "Apples")]),
    ])

    @Test func oneItemIsAHeaderWithIndentedCheckboxes() {
        #expect(builder.lines(forItems: [tree]) == [
            .header("Groceries"),
            .item("[ ] Milk"),
            .item("[ ] Fruit"),
            .item("\u{00A0}\u{00A0}\u{00A0}\u{00A0}[ ] Apples"),
        ])
    }

    @Test func itemsAreSeparatedByABlankLine() {
        let lines = builder.lines(forItems: [LabelNode(title: "A"), LabelNode(title: "B")])
        #expect(lines == [.header("A"), .blank, .header("B")])
    }

    @Test func sectionsSkipEmptyOnes() {
        let lines = builder.lines(forSections: [
            (title: "DO", items: [LabelNode(title: "Call")]),
            (title: "PLAN", items: []),
            (title: "#home", items: [LabelNode(title: "Mow")]),
        ])
        #expect(lines == [.header("DO"), .item("[ ] Call"), .blank, .header("#home"), .item("[ ] Mow")])
    }

    @Test func zplHasTheTitlesAndIsOneLabel() throws {
        let zpl = try builder.label(builder.lines(forItems: [tree])).zpl()
        #expect(zpl.hasPrefix("^XA"))
        #expect(zpl.contains("Groceries"))
        #expect(zpl.contains("\u{00A0}\u{00A0}\u{00A0}\u{00A0}[ ] Apples"))
        #expect(zpl.components(separatedBy: "^XZ").count == 2)
    }
}

struct PrintJobTests {
    @Test func sectionsJobSkipsEmptySections() {
        let job = PrintJob.sections([
            .init(title: "DO", items: [LabelNode(title: "Call")]),
            .init(title: "PLAN", items: []),
        ])
        #expect(job.lines() == [.header("DO"), .item("[ ] Call")])
    }

    @Test func gridSectionsUseTheCustomHeadings() throws {
        var names = QuadrantNames()
        try names.set("Now", .doFirst, .heading)
        let job = PrintJob.grid([:], quadrants: [.doFirst, .plan], names: names)
        #expect(job == .sections([.init(title: "Now", quadrant: .doFirst, items: []),
                                  .init(title: "NOT URGENT/IMPORTANT", quadrant: .plan, items: [])]))
    }
}
