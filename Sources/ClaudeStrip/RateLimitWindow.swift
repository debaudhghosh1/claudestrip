import Foundation

/// One plan rate-limit window (5-hour or weekly) as Claude Code reports it.
struct RateLimitWindow: Decodable {
    /// 0–100.
    let usedPercentage: Double
    let resetsAtEpochSeconds: TimeInterval

    var hasReset: Bool {
        resetsAtEpochSeconds <= Date().timeIntervalSince1970
    }

    /// Of two reports of a window, the fresher: the later reset, or for the
    /// same reset the higher use (use only grows within a window). Idle
    /// sessions keep sending what they last heard, so reports go stale.
    static func fresher(_ first: RateLimitWindow?, _ second: RateLimitWindow?) -> RateLimitWindow? {
        guard let first, let second else { return first ?? second }
        if first.resetsAtEpochSeconds != second.resetsAtEpochSeconds {
            return first.resetsAtEpochSeconds > second.resetsAtEpochSeconds ? first : second
        }
        return first.usedPercentage >= second.usedPercentage ? first : second
    }

    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAtEpochSeconds = "resets_at"
    }
}
