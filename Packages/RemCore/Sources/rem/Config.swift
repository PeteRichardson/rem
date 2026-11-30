import ArgumentParser
import Foundation
import RemCore

struct Config: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Show or change settings that sync to all devices.",
        subcommands: [QuadrantConfig.self])
}

struct QuadrantConfig: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "quadrant",
        abstract: "Show or change the name, heading and action text of a quadrant.",
        discussion: """
        The texts are in the store, so they sync to the Mac app and to all devices.
        A quadrant argument (here and in --quadrant) can be the raw name (do, plan, delegate,
        eliminate), the default title, or your title.

          rem config quadrant                          show all quadrants
          rem config quadrant do Now                   change the title of DO
          rem config quadrant do --heading "TODAY"     change the heading
          rem config quadrant do --reset               all texts of DO to the defaults
          rem config quadrant do --reset-title         only the title
        """)

    @Argument(help: "The quadrant. With no quadrant, show all.") var quadrant: String?
    @Argument(help: "The new title.") var title: String?
    @Option(help: "The new heading (the console grid and the printed labels).") var heading: String?
    @Option(help: "The new action text (the Mac app's outline).") var action: String?
    @Flag(help: "Reset the title, the heading and the action text to the defaults.") var reset = false
    @Flag(help: "Reset the title to the default.") var resetTitle = false
    @Flag(help: "Reset the heading to the default.") var resetHeading = false
    @Flag(help: "Reset the action text to the default.") var resetAction = false

    private var changes: [(QuadrantText, String)] {
        [(.title, title), (.heading, heading), (.action, action)].compactMap { text, value in value.map { (text, $0) } }
    }

    private var resets: [QuadrantText] {
        if reset { return QuadrantText.allCases }
        return [(QuadrantText.title, resetTitle), (.heading, resetHeading), (.action, resetAction)]
            .filter(\.1).map(\.0)
    }

    func validate() throws {
        if quadrant == nil, !changes.isEmpty || !resets.isEmpty {
            throw ValidationError("Give the quadrant to change, for example: rem config quadrant do Now")
        }
        if !changes.isEmpty, !resets.isEmpty { throw ValidationError("Change texts or reset them: not both.") }
    }

    func run() throws {
        let session = try Session.open()
        guard let quadrant else { return show(Quadrant.allCases, try session.repo.quadrantNames()) }
        let target = try session.quadrant(quadrant)
        // The title first: a title in use then stops the command before any change.
        for (text, value) in changes { try remCall { try session.repo.setQuadrantText(value, target, text) } }
        for text in resets { try remCall { try session.repo.resetQuadrantText(target, text) } }
        show([target], try session.repo.quadrantNames())
    }

    private func show(_ quadrants: [Quadrant], _ names: QuadrantNames) {
        for quadrant in quadrants {
            print(quadrant.rawValue)
            for text in QuadrantText.allCases {
                let mark = names.isCustom(quadrant, text) ? "" : "  (default)"
                print("  \(text.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0)) \(names.text(quadrant, text))\(mark)")
            }
        }
    }
}
