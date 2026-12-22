// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// `notcholino`: makes, tries and shares a plugin or an extension from a project of your own
@main
struct Notcholino {
    static let usage = """
    notcholino new plugin|extension <id> <Name> [folder]   a new project that works right away
    notcholino check [action ids...]                       build it, load it, and say what the app would show
    notcholino preview                                     build it and see its page (or its panel) in a window
    notcholino install                                     build it and put it where Notcholino loads it
    notcholino share <folder of your Notcholino fork>      copy it where a pull request adds it to the store

    <id> is 2 to 24 lowercase letters and digits; <Name> starts with a capital letter.
    Run every command but "new" in the folder of the project:  swift run notcholino check
    """

    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)        // in order with what the tools it runs print
        var args = Array(CommandLine.arguments.dropFirst())
        guard !args.isEmpty else { print(usage); exit(1) }
        let command = args.removeFirst()
        do {
            switch command {
            case "new": try Template.create(args)
            case "check": try Runner.check(try Project.here().build(), actions: args)
            case "preview": try Runner.preview(try Project.here().build())
            case "install": try Project.here().install()
            case "share": try Project.here().share(args)
            case "help", "-h", "--help": print(usage)
            default: throw Problem("There is no command \"\(command)\".\n\n\(usage)")
            }
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(1)
        }
    }
}

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}
