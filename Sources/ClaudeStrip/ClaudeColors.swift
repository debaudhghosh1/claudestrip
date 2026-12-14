import AppKit

extension NSColor {
    /// Claude's terracotta, as in its logo.
    static let claudeTerracotta = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)

    /// How full a session's context is, 0–100 toward auto-compact: green
    /// while there's room, then yellow, orange and red; grey until known.
    static func contextFullness(_ usedPercentage: Double?) -> NSColor {
        switch usedPercentage {
        case nil: return .secondaryLabelColor
        case let percentage? where percentage < 50: return .systemGreen
        case let percentage? where percentage < 75: return .systemYellow
        case let percentage? where percentage < 90: return .systemOrange
        default: return .systemRed
        }
    }
}
