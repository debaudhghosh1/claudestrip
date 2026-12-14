import Foundation

/// A live Claude Code session.
struct ClaudeSession {
    var transcriptPath: String?
    var workingDirectory: String?
    /// Its terminal device, e.g. "ttys003".
    var terminalDevice: String?
    /// cmux's id for the terminal it runs in, when it runs in cmux.
    var cmuxSurfaceID: String?
    /// The app the session runs in, e.g. "com.cmuxterm.app".
    var terminalBundleID: String?
    /// Its latest prompt or other activity: among the sessions in one app,
    /// the latest is taken to be the one you're using.
    var lastActiveAt = Date()
    /// How far its context is toward auto-compact, 0–100, from the status line.
    var contextUsedPercentage: Double?
    /// When its current turn started; nil while it's idle.
    var workingSince: Date?
    /// When it last finished a turn.
    var finishedAt: Date?
    /// Last time its app was in front, so you've seen anything before it.
    var seenAt = Date()
    /// What it's waiting for your permission to do, e.g. "Bash: git push".
    var pendingPermission: String?
}
