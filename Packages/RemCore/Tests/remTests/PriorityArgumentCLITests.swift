import RemCore
import Testing
@testable import rem

/// The CLI side of issue #30: the user's quadrant titles as priority arguments.
struct PriorityArgumentCLITests {
    /// The titles that the user set: Urgent, High, Normal and Low.
    static let names: QuadrantNames = {
        var names = QuadrantNames()
        names[.doFirst, .title] = "Urgent"
        names[.plan, .title] = "High"
        names[.delegate, .title] = "Normal"
        names[.eliminate, .title] = "Low"
        return names
    }()

    @Test func theShortFormAcceptsATitle() {
        let arguments = TAliases.rewrite(["Urgent", "Call", "the", "bank"], names: { Self.names })
        #expect(arguments == ["add", "--pri", "Urgent", "--show-grid", "--", "Call", "the", "bank"])
    }

    @Test(arguments: [["list", "--flat"], ["ui", "Call", "the", "bank"], ["--json"], ["Urgent"]])
    func theRewriteReadsNoNamesWhenItDoesNotNeedThem(_ arguments: [String]) {
        _ = TAliases.rewrite(arguments, names: { Issue.record("names were read"); return Self.names })
    }

    @Test func anUnknownFirstWordIsNotChanged() {
        #expect(TAliases.rewrite(["Soon", "Call"], names: { Self.names }) == ["Soon", "Call"])
    }

    @Test func theCommandNamesInRemCoreMatchTheCLI() {
        let subcommands = Rem.configuration.subcommands.map { $0.configuration.commandName ?? "\($0)".lowercased() }
        let cli = Set(subcommands + ["help"] + TAliases.shortCommands.keys)
        #expect(QuadrantNames.commandNames == cli)
    }

    /// With a sign (#31): `Urgent+` is DO high; ELIMINATE ignores the sign.
    @Test(arguments: [
        ("Urgent", Quadrant.doFirst, Rank.normal), ("uil", .doFirst, .low), ("low", .eliminate, .normal),
        ("Urgent+", .doFirst, .high), ("high-", .plan, .low), ("Low+", .eliminate, .normal),
    ])
    func parsePriorityAcceptsATitleOrATName(_ text: String, _ quadrant: Quadrant, _ rank: Rank) throws {
        let priority = try parsePriority(text, names: Self.names)
        #expect(priority.quadrant == quadrant && priority.rank == rank)
    }

    /// Issue #31: `rem Urgent+ Call the bank` adds the item to DO with the high rank.
    @Test func theShortFormAcceptsATitleWithASign() {
        let arguments = TAliases.rewrite(["Urgent+", "Call"], names: { Self.names })
        #expect(arguments == ["add", "--pri", "Urgent+", "--show-grid", "--", "Call"])
    }

    @Test func theErrorNamesTheTitles() {
        do {
            _ = try parsePriority("Soon", names: Self.names)
            Issue.record("no error")
        } catch {
            let message = "\(error)"
            #expect(message.contains("Urgent") && message.contains("Low") && message.contains("uih"))
            #expect(message.contains("Urgent+"), "the error tells about the sign (#31)")
        }
    }
}
