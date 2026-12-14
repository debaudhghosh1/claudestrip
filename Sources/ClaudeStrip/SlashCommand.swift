import Foundation

/// A command offered on the Touch Bar, e.g. "/resume".
struct SlashCommand: Equatable {
    let name: String
    /// True when you usually type something after it ("/btw <question>"),
    /// so tapping it should leave the cursor there instead of pressing Return.
    let takesArguments: Bool
}
