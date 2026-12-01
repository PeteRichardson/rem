import Testing
@testable import RemCore

extension QuadrantNames {
    /// The titles that the user set in issue #30: Urgent, High, Normal and Low.
    static let urgentHighNormalLow: QuadrantNames = {
        var names = QuadrantNames()
        names[.doFirst, .title] = "Urgent"
        names[.plan, .title] = "High"
        names[.delegate, .title] = "Normal"
        names[.eliminate, .title] = "Low"
        return names
    }()
}

/// A priority argument on the command line and in quick entry (issue #30).
struct PriorityArgumentTests {
    let names = QuadrantNames.urgentHighNormalLow

    /// The user's title, the raw value and the default title, in any case.
    @Test(arguments: [
        ("Urgent", Quadrant.doFirst), ("high", .plan), ("NORMAL", .delegate), ("Low", .eliminate),
        ("do", .doFirst), ("PLAN", .plan), ("Delegate", .delegate), ("eliminate", .eliminate),
    ])
    func aQuadrantNameSetsTheQuadrantWithTheNormalRank(_ argument: String, _ quadrant: Quadrant) throws {
        let priority = try #require(names.priority(argument: argument))
        #expect(priority.quadrant == quadrant)
        #expect(priority.rank == .normal)
    }

    @Test(arguments: [("uih", Quadrant.doFirst, Rank.high), ("nuil", .plan, .low), ("8", .delegate, .normal)])
    func aTNameOrDigitSetsTheQuadrantAndTheRank(_ argument: String, _ quadrant: Quadrant, _ rank: Rank) throws {
        let priority = try #require(names.priority(argument: argument))
        #expect(priority.quadrant == quadrant)
        #expect(priority.rank == rank)
    }

    @Test(arguments: ["Urgentx", "", "10", "f76"])
    func anUnknownWordIsNotAPriority(_ argument: String) {
        #expect(names.priority(argument: argument) == nil)
    }

    @Test func withoutBuiltInNamesOnlyTheUserTitlesAndTNamesAreAccepted() {
        #expect(names.priority(argument: "urgent", builtInNames: false) == .ui)
        #expect(names.priority(argument: "uil", builtInNames: false) == .uil)
        #expect(names.priority(argument: "plan", builtInNames: false) == nil)
        #expect(names.priority(argument: "DO", builtInNames: false) == nil)
    }
}
