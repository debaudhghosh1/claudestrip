import Foundation

/// The session JSON Claude Code pipes to its status-line command, which the
/// installer points at claudestrip-relay.sh. Read here: the plan rate limits,
/// which Claude Code sends to subscribers only, after the session's first
/// response, either window possibly missing; and how full the session's
/// context is, null early in a session.
/// See: https://code.claude.com/docs/en/statusline
struct StatusLineUpdate: Decodable {
    let sessionId: String?
    let fiveHour: RateLimitWindow?
    let sevenDay: RateLimitWindow?
    /// How far the context is toward auto-compact, 0–100.
    let contextUsedPercentage: Double?

    private enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case rateLimits = "rate_limits"
        case contextWindow = "context_window"
    }

    private enum ContextWindowKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
    }

    private enum WindowKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try container.decodeIfPresent(String.self, forKey: .sessionId)
        let windows = try? container.nestedContainer(keyedBy: WindowKeys.self, forKey: .rateLimits)
        fiveHour = try windows?.decodeIfPresent(RateLimitWindow.self, forKey: .fiveHour)
        sevenDay = try windows?.decodeIfPresent(RateLimitWindow.self, forKey: .sevenDay)
        let contextWindow = try? container.nestedContainer(keyedBy: ContextWindowKeys.self, forKey: .contextWindow)
        contextUsedPercentage = try contextWindow?.decodeIfPresent(Double.self, forKey: .usedPercentage)
    }
}
