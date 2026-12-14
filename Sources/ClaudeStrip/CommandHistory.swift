import Foundation

/// Ranks the slash commands you actually use, from the prompt history
/// Claude Code keeps in ~/.claude/history.jsonl (one JSON object per prompt,
/// the typed text under "display").
enum CommandHistory {
    /// Below this many uses a command is a typo or a one-off, not a habit.
    private static let minimumUses = 2
    private static let commandPattern = try! NSRegularExpression(pattern: "^/[a-z][a-z0-9:_-]*$")

    /// The `pinned` commands, then your `limit` most used, without repeats.
    static func commands(pinned: [String], limit: Int) -> [SlashCommand] {
        let mostUsed = mostUsedCommands(limit: limit)
        let pinnedCommands = pinned.map { name in
            mostUsed.first { $0.name == name } ?? SlashCommand(name: name, takesArguments: false)
        }
        return pinnedCommands + mostUsed.filter { !pinned.contains($0.name) }
    }

    /// Most used first; empty if there is no history yet. A command "takes
    /// arguments" when you gave it some in most of its uses.
    private static func mostUsedCommands(limit: Int) -> [SlashCommand] {
        let historyURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/history.jsonl")
        guard let history = try? Data(contentsOf: historyURL) else { return [] }

        var useCounts: [String: Int] = [:]
        var usesWithArguments: [String: Int] = [:]
        for line in history.split(separator: UInt8(ascii: "\n")) {
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let prompt = (entry["display"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  prompt.hasPrefix("/") else { continue }
            let words = prompt.split(separator: " ", maxSplits: 1)
            let name = String(words[0])
            guard commandPattern.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
            else { continue }
            useCounts[name, default: 0] += 1
            if words.count > 1 { usesWithArguments[name, default: 0] += 1 }
        }

        return useCounts
            .filter { $0.value >= minimumUses }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map { name, uses in
                SlashCommand(name: name, takesArguments: usesWithArguments[name, default: 0] * 2 > uses)
            }
    }
}
