import Foundation

/// User-editable settings, loaded from ~/.claudestrip/config.json.
/// Every key is optional.
struct Config: Decodable {
    /// Commands pinned to the front of the command strip; your most-used
    /// commands from ~/.claude/history.jsonl follow automatically.
    var pinnedCommands: [String] = []

    /// Apps that count as "a terminal running Claude Code". The Touch Bar
    /// only takes over while one of these is frontmost.
    var terminalBundleIDs: [String] = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "com.github.wez.wezterm",
        "net.kovidgoyal.kitty",
        "com.mitchellh.ghostty",
        "org.alacritty",
        "co.zeit.hyper",
        "com.cmuxterm.app",
        "com.jetbrains.intellij",    // IntelliJ IDEA's built-in terminal
        "com.jetbrains.intellij.ce",
        "com.anthropic.claudefordesktop", // the Claude desktop app
        "com.anthropic.claude-code",
    ]

    /// Show the context size and token totals of the followed session.
    var showUsage = true

    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claudestrip", isDirectory: true)
    }

    static var socketPath: String {
        directory.appendingPathComponent("claudestrip.sock").path
    }

    static func load() -> Config {
        let url = directory.appendingPathComponent("config.json")
        guard let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(Config.self, from: data)
        else {
            return Config()
        }
        return config
    }

    private enum CodingKeys: String, CodingKey {
        case pinnedCommands, terminalBundleIDs, showUsage
    }

    init() {}

    /// Keys missing from config.json keep their defaults.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Config()
        pinnedCommands = try container.decodeIfPresent([String].self, forKey: .pinnedCommands) ?? defaults.pinnedCommands
        terminalBundleIDs = try container.decodeIfPresent([String].self, forKey: .terminalBundleIDs) ?? defaults.terminalBundleIDs
        showUsage = try container.decodeIfPresent(Bool.self, forKey: .showUsage) ?? defaults.showUsage
    }
}
