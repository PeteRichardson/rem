import Testing
@testable import RemCore

struct QuadrantNamesTests {
    @Test func defaultsAreTheMatrixNames() {
        let names = QuadrantNames()
        #expect(names.title(.doFirst) == "DO")
        #expect(names.title(.eliminate) == "ELIMINATE")
        #expect(names.heading(.plan) == "NOT URGENT/IMPORTANT")
        #expect(names.action(.delegate) == "Delegate it.")
    }

    @Test func customTextReplacesTheDefault() {
        var names = QuadrantNames()
        names[.doFirst, .title] = "NOW"
        names[.plan, .heading] = "LATER"
        names[.eliminate, .action] = "Forget it."
        #expect(names.title(.doFirst) == "NOW")
        #expect(names.heading(.plan) == "LATER")
        #expect(names.action(.eliminate) == "Forget it.")
        #expect(names.title(.plan) == "PLAN")
        #expect(names.isCustom(.doFirst, .title))
        #expect(!names.isCustom(.plan, .title))
    }

    @Test func argumentAcceptsRawValueDefaultTitleAndCustomTitle() {
        var names = QuadrantNames()
        names[.doFirst, .title] = "Now"
        #expect(names.quadrant(argument: "do") == .doFirst)
        #expect(names.quadrant(argument: "DO") == .doFirst)
        #expect(names.quadrant(argument: "now") == .doFirst)
        #expect(names.quadrant(argument: "Delegate") == .delegate)
        #expect(names.quadrant(argument: "nope") == nil)
    }

    @Test func setTrimsTheText() throws {
        var names = QuadrantNames()
        try names.set("  Now ", .doFirst, .title)
        #expect(names.title(.doFirst) == "Now")
    }

    @Test(arguments: [QuadrantText.title, .heading, .action])
    func setRejectsEmptyText(_ text: QuadrantText) {
        var names = QuadrantNames()
        #expect(throws: RemError.self) { try names.set("   ", .plan, text) }
        #expect(!names.isCustom(.plan, text))
    }

    @Test(arguments: ["plan", "PLAN", "Later"])
    func setRejectsATitleThatAnotherQuadrantUses(_ title: String) throws {
        var names = QuadrantNames()
        try names.set("Later", .plan, .title)
        #expect(throws: RemError.self) { try names.set(title, .doFirst, .title) }
        #expect(names.title(.doFirst) == "DO")
    }

    @Test func aQuadrantCanUseItsOwnDefaultTitleAgain() throws {
        var names = QuadrantNames()
        try names.set("Now", .doFirst, .title)
        try names.set("do", .doFirst, .title)
        #expect(names.title(.doFirst) == "do")
    }

    @Test func headingsAndActionsCanBeTheSame() throws {
        var names = QuadrantNames()
        try names.set("Soon", .doFirst, .heading)
        try names.set("Soon", .plan, .heading)
        #expect(names.heading(.plan) == "Soon")
    }
}

/// A title is also a priority argument and a first CLI word, so it must have one meaning (#30).
struct QuadrantTitleReservedTests {
    /// `t` names and digits, and words that start a CLI command line.
    @Test(arguments: ["ui", "NUNI", "uih", "2", "0", "list", "Add", "pri", "m", "c", "d", "h", "help", "config"])
    func setRejectsAReservedWordAsATitle(_ title: String) {
        var names = QuadrantNames()
        #expect(throws: RemError.self) { try names.set(title, .plan, .title) }
        #expect(!names.isCustom(.plan, .title))
    }

    @Test func headingsAndActionsCanUseReservedWords() throws {
        var names = QuadrantNames()
        try names.set("list", .doFirst, .heading)
        try names.set("ui", .doFirst, .action)
        #expect(names.heading(.doFirst) == "list")
    }
}

/// Issue #31: "Urgent+" is DO with the high rank, so no other quadrant can use it as a title.
struct QuadrantTitleSignTests {
    @Test(arguments: ["Urgent+", "urgent-", "do+", "DO-"])
    func setRejectsAnotherQuadrantsNameWithASign(_ title: String) throws {
        var names = QuadrantNames()
        try names.set("Urgent", .doFirst, .title)
        #expect(throws: RemError.self) { try names.set(title, .plan, .title) }
        #expect(!names.isCustom(.plan, .title))
    }

    /// The other direction: with DO named "Soon+", "Soon" for PLAN makes "Soon+" mean two things.
    @Test func setRejectsATitleThatIsAnotherQuadrantsTitleWithoutItsSign() throws {
        var names = QuadrantNames()
        try names.set("Soon+", .doFirst, .title)
        #expect(throws: RemError.self) { try names.set("Soon", .plan, .title) }
    }

    @Test(arguments: ["Urgent+", "C++", "Later-"])
    func aTitleCanEndInASign(_ title: String) throws {
        var names = QuadrantNames()
        try names.set("Urgent", .doFirst, .title)
        try names.set(title, .doFirst, .title)
        #expect(names.title(.doFirst) == title)
    }
}
