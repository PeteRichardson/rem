import Testing
@testable import RemCore

// Ported from t's Tests/t_tests/Priority_tests.swift, plus the quadrant/rank mapping.
struct QuadrantTests {
    @Test func everyNameRoundTrips() {
        for priority in TPriority.allCases {
            #expect(TPriority(name: priority.name) == priority)
            #expect(TPriority(name: priority.name.uppercased()) == priority)
        }
    }

    @Test func everyDigitRoundTrips() {
        for priority in TPriority.allCases {
            #expect(TPriority(name: "\(priority.rawValue)") == priority)
        }
    }

    @Test(arguments: ["bogus", "42", "", "-1"])
    func invalidNamesAreRejected(_ name: String) {
        #expect(TPriority(name: name) == nil)
    }

    @Test func tTableMatchesTheReadme() {
        let expected: [(TPriority, Quadrant, Rank)] = [
            (.uih, .doFirst, .high), (.ui, .doFirst, .normal), (.uil, .doFirst, .low),
            (.nuih, .plan, .high), (.nui, .plan, .normal), (.nuil, .plan, .low),
            (.unih, .delegate, .high), (.uni, .delegate, .normal), (.unil, .delegate, .low),
            (.nuni, .eliminate, .normal),
        ]
        for (priority, quadrant, rank) in expected {
            #expect(priority.quadrant == quadrant)
            #expect(priority.rank == rank)
            #expect(TPriority(quadrant: quadrant, rank: rank) == priority)
        }
        #expect(TPriority(quadrant: .eliminate, rank: .high) == .nuni)
    }

    @Test func quadrantFlags() {
        #expect(Quadrant(urgent: true, important: true) == .doFirst)
        #expect(Quadrant(urgent: false, important: true) == .plan)
        #expect(Quadrant(urgent: true, important: false) == .delegate)
        #expect(Quadrant(urgent: false, important: false) == .eliminate)
        for quadrant in Quadrant.allCases {
            #expect(Quadrant(urgent: quadrant.isUrgent, important: quadrant.isImportant) == quadrant)
        }
    }

    @Test func quadrantArguments() {
        #expect(Quadrant(argument: "do") == .doFirst)
        #expect(Quadrant(argument: "PLAN") == .plan)
        #expect(Quadrant(argument: "Delegate") == .delegate)
        #expect(Quadrant(argument: "nope") == nil)
    }

    @Test func outOfRangeRemindersPriorityIsEliminate() {
        #expect(TPriority(remindersPriority: 12) == .nuni)
        #expect(TPriority(remindersPriority: 5) == .nui)
    }
}
