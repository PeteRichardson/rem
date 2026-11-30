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

        `t` short forms:
          rem ui Change Netflix password   add an item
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
        let arguments = TAliases.rewrite(Array(CommandLine.arguments.dropFirst()))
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
    static let shortCommands = ["c": "done", "d": "delete", "m": "prio", "h": "--help"]

    static func rewrite(_ arguments: [String]) -> [String] {
        guard let first = arguments.first else { return arguments }
        let rest = Array(arguments.dropFirst())
        if let command = shortCommands[first.lowercased()] {
            // As in `t`, the grid follows a change.
            return command == "--help" ? [command] : [command, "--show-grid"] + rest
        }
        if TPriority(name: first) != nil, !rest.isEmpty {
            return ["add", "--prio", first, "--show-grid", "--"] + rest
        }
        return arguments
    }
}
