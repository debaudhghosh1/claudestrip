import Foundation

/// Which of its two layouts the Touch Bar shows.
enum TouchBarMode: Equatable {
    /// Limits, context, usage and the command strip.
    case idle
    /// A permission prompt, e.g. "Bash: git push", with its answers.
    case permission(request: String)
}
