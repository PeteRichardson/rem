import ArgumentParser
import Foundation
import RemCore
import SwiftData

@main
struct Rem: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rem",
        abstract: "To-do items in an Eisenhower grid, with sub-items and tags.",
        discussion: """
        Each item has a short hex ID (3 or more characters). Any unique prefix of an ID is accepted.

        Priorities (as in `t`): a name or a digit sets the quadrant and the order in it.
          DO         urgent, important        uih 1   ui 2    uil 3
          PLAN       not urgent, important    nuih 4  nui 5   nuil 6
          DELEGATE   urgent, not important    unih 7  uni 8   unil 9
          ELIMINATE  not urgent or important  nuni 0
        A quadrant name (as `rem config quadrant` shows it) is also a priority. It sets the
        normal rank: if DO is named Urgent, `rem m Urgent a28` is the same as `rem m ui a28`.
        A + or - after the name sets the high or low rank: `Urgent+` is uih, `Urgent-` is uil.

        `t` short forms:
          rem ui Change Netflix password   add an item (or: rem <quadrant name> ...)
          rem c 9d2                        complete
          rem d 9d2                        delete
          rem m uni a28                    change priority

        Quadrant names: `rem config quadrant` changes them on all devices.

        Store: $\(StoreLocation.overrideVariable), else the shared Rem store.
        """,
        version: "0.1.0",
        subcommands: [Grid.self, List.self, Add.self, Edit.self, Move.self, Prio.self, TagCommand.self,
                      Tags.self, Done.self, Undone.self, Delete.self, PrintCommand.self, Import.self,
                      Config.self, Install.self],
        defaultSubcommand: Grid.self
    )

    static func main() async {
        let arguments = TAliases.rewrite(Array(CommandLine.arguments.dropFirst()), names: Session.quadrantNames)
        // An open Rem app reloads when the CLI has saved a change.
        let saves = SaveWatch()
        defer { if saves.saved { StoreChangeSignal.post() } }
        do {
            var command = try parseAsRoot(arguments)
            if var asyncCommand = command as? AsyncParsableCommand {
                try await asyncCommand.run()
            } else {
                try command.run()
            }
        } catch {
            if saves.saved { StoreChangeSignal.post() }
            exit(withError: error)
        }
    }
}

/// Records if any model context of this process saved.
final class SaveWatch: @unchecked Sendable {
    private(set) var saved = false
    private var token: NSObjectProtocol?

    init() {
        token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil,
                                                       queue: nil) { [unowned self] _ in saved = true }
    }
}

/// `t`'s short forms, rewritten to subcommands before parsing.
enum TAliases {
    static let shortCommands = ["c": "done", "d": "delete", "m": "pri", "h": "--help"]

    /// `names` reads the user's quadrant titles. It is called only when the first word is
    /// not a command, an option or a `t` priority, so that most commands do not read them.
    static func rewrite(_ arguments: [String], names: () -> QuadrantNames) -> [String] {
        guard let first = arguments.first else { return arguments }
        let rest = Array(arguments.dropFirst())
        if let command = shortCommands[first.lowercased()] {
            // As in `t`, the grid follows a change.
            return command == "--help" ? [command] : [command, "--show-grid"] + rest
        }
        guard !rest.isEmpty, !first.hasPrefix("-"), !QuadrantNames.commandNames.contains(first.lowercased()) else {
            return arguments
        }
        if TPriority(name: first) != nil || names().priority(argument: first) != nil {
            return ["add", "--pri", first, "--show-grid", "--"] + rest
        }
        return arguments
    }
}
