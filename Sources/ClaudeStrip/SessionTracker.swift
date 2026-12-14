import Foundation

/// The live Claude Code sessions and which one the Touch Bar follows. Fed by
/// hook events, the status line and the session files on disk.
final class SessionTracker {
    /// Live sessions, keyed by session id.
    private(set) var sessions: [String: ClaudeSession] = [:]
    /// The session the Touch Bar shows: see follow(frontmostBundleID:focusedSessionIDs:).
    private(set) var followedSessionID: String?

    var followedSession: ClaudeSession? {
        followedSessionID.flatMap { sessions[$0] }
    }

    /// Any event but SessionEnd proves its session is alive, which also picks
    /// up sessions that started before ClaudeStrip was (re)launched.
    func apply(_ event: HookEvent) {
        guard let id = event.sessionId else { return }
        guard event.name != .sessionEnd else {
            sessions[id] = nil
            return
        }
        var session = sessions[id] ?? ClaudeSession()
        if let transcriptPath = event.transcriptPath {
            session.transcriptPath = transcriptPath
        }
        switch event.name {
        case .userPromptSubmit?:
            session.lastActiveAt = Date()
            session.pendingPermission = nil
        case .permissionRequest?:
            session.pendingPermission = event.permissionSummary
        case .postToolUse?, .stop?:
            // The tool ran, or the turn ended: no prompt is waiting.
            session.pendingPermission = nil
        default:
            break
        }
        sessions[id] = session
        if event.name == .sessionStart {
            discoverRunningSessions()
        }
    }

    /// From the status line: how far the session is toward auto-compact.
    func updateContextUsedPercentage(_ percentage: Double, ofSession id: String) {
        sessions[id]?.contextUsedPercentage = percentage
    }

    /// Adds the sessions Claude Code is running, with the app each runs in
    /// and whether it's working, so they are known before their next prompt.
    /// What only the hooks and status line tell is kept.
    func discoverRunningSessions() {
        for (id, discovered) in RunningSessions.discover() {
            var session = discovered
            if let known = sessions[id] {
                session.lastActiveAt = max(known.lastActiveAt, discovered.lastActiveAt)
                session.contextUsedPercentage = known.contextUsedPercentage
                session.seenAt = known.seenAt
                // An idle session is waiting for no permission: the turn ended,
                // perhaps by a rejection, which sends no PostToolUse.
                session.pendingPermission = discovered.workingSince == nil ? nil : known.pendingPermission
            }
            sessions[id] = session
        }
    }

    func sessionsRunning(in bundleID: String?) -> [String: ClaudeSession] {
        sessions.filter { $0.value.terminalBundleID == bundleID }
    }

    /// Sessions in the app in front count as seen.
    func markSeen(runningIn bundleID: String?) {
        for id in sessionsRunning(in: bundleID).keys {
            sessions[id]?.seenAt = Date()
        }
    }

    /// Follows the session in the front app's focused tab or window. Where
    /// the app can't say, or several sessions share it, the most recently
    /// active one wins; with none in front, any session.
    @discardableResult
    func follow(frontmostBundleID: String?, focusedSessionIDs: Set<String>?) -> ClaudeSession? {
        let inFront = sessionsRunning(in: frontmostBundleID)
        let focused = inFront.filter { focusedSessionIDs?.contains($0.key) ?? false }
        let candidates = !focused.isEmpty ? focused : !inFront.isEmpty ? inFront : sessions
        followedSessionID = candidates.max { $0.value.lastActiveAt < $1.value.lastActiveAt }?.key
        return followedSession
    }

    /// You answered the followed session's permission prompt on the bar.
    func clearFollowedSessionPermission() {
        guard let followedSessionID else { return }
        sessions[followedSessionID]?.pendingPermission = nil
    }

    /// Other sessions that need you: waiting for a permission, or finished
    /// since you were last in their app. Permission requests first, then
    /// the longest waiting.
    func waitingSessions() -> [ClaudeSession] {
        sessions
            .filter { id, session in
                id != followedSessionID && (session.pendingPermission != nil
                    || (session.workingSince == nil && (session.finishedAt ?? .distantPast) > session.seenAt))
            }
            .map(\.value)
            .sorted { first, second in
                if (first.pendingPermission != nil) != (second.pendingPermission != nil) {
                    return first.pendingPermission != nil
                }
                return (first.finishedAt ?? .distantPast) < (second.finishedAt ?? .distantPast)
            }
    }
}
