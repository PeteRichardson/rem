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

    /// Issue #31: a `+` or `-` after any quadrant name sets the high or low rank.
    @Test(arguments: [
        ("Urgent+", TPriority.uih), ("urgent-", .uil), ("do+", .uih), ("PLAN-", .nuil),
        ("High+", .nuih), ("Delegate-", .unil), ("normal+", .unih),
    ])
    func aSignAfterAQuadrantNameSetsTheRank(_ argument: String, _ expected: TPriority) {
        #expect(names.priority(argument: argument) == expected)
    }

    /// ELIMINATE has one rank only, so the sign is ignored, as `t` does.
    @Test(arguments: ["Low+", "eliminate-", "ELIMINATE+"])
    func aSignAfterEliminateIsIgnored(_ argument: String) {
        #expect(names.priority(argument: argument) == .nuni)
    }

    /// An exact title wins over a sign: with the title "C++", "C++" is that quadrant at the
    /// normal rank, and "C+++" is its high rank.
    @Test func anExactTitleWinsOverASign() {
        var names = QuadrantNames()
        names[.plan, .title] = "C++"
        #expect(names.priority(argument: "c++") == .nui)
        #expect(names.priority(argument: "C+++") == .nuih)
        #expect(names.priority(argument: "C++-") == .nuil)
    }

    @Test(arguments: ["Urgentx", "", "10", "f76", "+", "-", "Urgent++", "Urgent+-", "ui+", "2-"])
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
