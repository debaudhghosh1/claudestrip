import Foundation

/// The Claude Code hook events the installer registers ClaudeStrip for.
enum HookEventName: String {
    case sessionStart = "SessionStart"
    case sessionEnd = "SessionEnd"
    case notification = "Notification"
    case stop = "Stop"
    case userPromptSubmit = "UserPromptSubmit"
    case permissionRequest = "PermissionRequest"
    case postToolUse = "PostToolUse"

    /// Events that need you, so they bring the bar back after ‹; tool calls don't.
    var bringsBarBack: Bool {
        [.sessionStart, .userPromptSubmit, .permissionRequest, .stop].contains(self)
    }
}
