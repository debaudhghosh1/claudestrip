import Foundation

/// One event forwarded from a Claude Code hook. Claude Code pipes JSON to
/// hook commands on stdin; the relay script passes it to the app's unix
/// socket untouched, so the fields here mirror the official hook input.
/// See: https://code.claude.com/docs/en/hooks
struct HookEvent: Decodable {
    let hookEventName: String
    let sessionId: String?
    let transcriptPath: String?
    /// Present on PermissionRequest and PostToolUse events.
    let toolName: String?
    let toolInput: ToolInput?

    enum CodingKeys: String, CodingKey {
        case hookEventName = "hook_event_name"
        case sessionId = "session_id"
        case transcriptPath = "transcript_path"
        case toolName = "tool_name"
        case toolInput = "tool_input"
    }

    /// Nil for an event ClaudeStrip doesn't register for.
    var name: HookEventName? {
        HookEventName(rawValue: hookEventName)
    }

    /// What a PermissionRequest asks to do, e.g. "Bash: git push origin main"
    /// or "Edit: AppDelegate.swift"; the tool name alone for other tools.
    var permissionSummary: String {
        let toolName = toolName ?? "a tool"
        let detail = toolInput?.command
            ?? toolInput?.filePath.map { URL(fileURLWithPath: $0).lastPathComponent }
            ?? toolInput?.url.flatMap { URL(string: $0)?.host }
            ?? toolInput?.pattern
        return detail.map { "\(toolName): \($0)" } ?? toolName
    }
}
