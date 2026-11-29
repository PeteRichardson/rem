import Testing
@testable import RemCore

struct ConsoleGridTests {
    let rows: [Quadrant: [ConsoleGrid.Row]] = [
        .doFirst: [ConsoleGrid.Row(isCompleted: false, id: "9d2", digit: 1, title: "ride bike")],
        .plan: [ConsoleGrid.Row(isCompleted: false, id: "c08", digit: 5, title: "Book flights to Lisbon")],
        .delegate: [ConsoleGrid.Row(isCompleted: true, id: "d33", digit: 8, title: "Call Bob")],
    ]

    @Test func everyLineHasTheSameWidth() {
        let lines = ConsoleGrid(quadrants: rows, columns: 120, color: false).render()
        #expect(lines.count == 5)
        #expect(Set(lines.map(\.count)).count == 1)
        #expect(lines[0].hasPrefix("╭─ URGENT/IMPORTANT "))
        #expect(lines[0].contains("┬─ NOT URGENT/IMPORTANT "))
        #expect(lines[1].contains("   9d2 1 ride bike"))
        #expect(lines[2].contains("├─ URGENT/NOT IMPORTANT ") && lines[2].contains("┼─ NOT URGENT/NOT IMPORTANT "))
        #expect(lines[3].contains("✔  d33 8 Call Bob"))
    }

    @Test func narrowTerminalTruncatesTitles() {
        let lines = ConsoleGrid(quadrants: rows, columns: 50, color: false).render()
        #expect(lines.allSatisfy { $0.count <= 50 })
        #expect(Set(lines.map(\.count)).count == 1)
        #expect(lines[1].contains("…"))
    }

    @Test func emptyGridStillDraws() {
        let lines = ConsoleGrid(quadrants: [:], columns: 80, color: false).render()
        #expect(lines.count == 5)
        #expect(Set(lines.map(\.count)).count == 1)
    }

    @Test func subItemsAreIndentedUnderTheirParent() {
        let tree: [Quadrant: [ConsoleGrid.Row]] = [.plan: [
            ConsoleGrid.Row(isCompleted: false, id: "03e", digit: 4, title: "Trip (0/1)"),
            ConsoleGrid.Row(isCompleted: false, id: "a11", digit: 4, title: "Book flight", depth: 1),
            ConsoleGrid.Row(isCompleted: false, id: "b22", digit: 4, title: "Pick seats", depth: 2),
        ]]
        let lines = ConsoleGrid(quadrants: tree, columns: 120, color: false).render()
        #expect(lines.count == 7)
        #expect(Set(lines.map(\.count)).count == 1)
        #expect(lines[1].contains("   03e 4 Trip (0/1)"))
        #expect(lines[2].contains("   a11 4   Book flight"))
        #expect(lines[3].contains("   b22 4     Pick seats"))
    }

    @Test func colorAddsEscapes() {
        let lines = ConsoleGrid(quadrants: rows, columns: 120, color: true).render()
        #expect(lines[1].contains("\u{1B}[38;5;210m9d2"))
    }
}
