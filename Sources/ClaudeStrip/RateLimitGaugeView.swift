import AppKit

/// One rate-limit window on the Touch Bar, drawn in a single row:
///
///   5H  ▰▰▰▰▱▱▱▱▱  42%  ↻ 2h10m
///
/// The bar fills in Claude's terracotta and turns red from the warning level.
final class RateLimitGaugeView: NSView {
    /// From this much of a window used, the gauge turns red.
    static let warningPercentage = 80.0

    private static let titleFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private static let percentageFont = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium)
    private static let resetFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    private static let barWidth: CGFloat = 52
    private static let barHeight: CGFloat = 6
    private static let gap: CGFloat = 7

    private let title: String
    private var rateLimitWindow: RateLimitWindow?

    init(title: String) {
        self.title = title
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(_ rateLimitWindow: RateLimitWindow?) {
        self.rateLimitWindow = rateLimitWindow
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize {
        let textWidth = [title.size(withAttributes: [.font: Self.titleFont]).width,
                         "100%".size(withAttributes: [.font: Self.percentageFont]).width,
                         resetText.size(withAttributes: [.font: Self.resetFont]).width].reduce(0, +)
        return NSSize(width: ceil(textWidth + Self.barWidth + Self.gap * 3), height: 30)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let rateLimitWindow else { return }
        let usedFraction = min(max(rateLimitWindow.usedPercentage / 100, 0), 1)
        let isWarning = rateLimitWindow.usedPercentage >= Self.warningPercentage
        var x: CGFloat = 0

        x = drawText(title, font: Self.titleFont, color: .secondaryLabelColor, at: x) + Self.gap

        let trackRect = NSRect(x: x, y: (bounds.height - Self.barHeight) / 2,
                               width: Self.barWidth, height: Self.barHeight)
        let radius = Self.barHeight / 2
        NSColor.white.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius).fill()
        if usedFraction > 0 {
            var fillRect = trackRect
            fillRect.size.width = max(Self.barHeight, trackRect.width * usedFraction)
            (isWarning ? NSColor.systemRed : .claudeTerracotta).setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius).fill()
        }
        x = trackRect.maxX + Self.gap

        x = drawText("\(Int(rateLimitWindow.usedPercentage.rounded()))%", font: Self.percentageFont,
                     color: isWarning ? .systemRed : .labelColor, at: x) + Self.gap
        _ = drawText(resetText, font: Self.resetFont, color: .secondaryLabelColor, at: x)
    }

    /// Draws `text` vertically centred at `x`; returns where it ends.
    private func drawText(_ text: String, font: NSFont, color: NSColor, at x: CGFloat) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: x, y: (bounds.height - size.height) / 2), withAttributes: attributes)
        return x + size.width
    }

    /// "↻ 42m", "↻ 2h10m" or "↻ 3d4h" until the window resets.
    private var resetText: String {
        guard let rateLimitWindow else { return "" }
        let minutes = max(0, Int(rateLimitWindow.resetsAtEpochSeconds - Date().timeIntervalSince1970) / 60)
        switch minutes {
        case ..<60: return "↻ \(minutes)m"
        case ..<(24 * 60): return "↻ \(minutes / 60)h\(String(format: "%02d", minutes % 60))m"
        default: return "↻ \(minutes / (24 * 60))d\((minutes / 60) % 24)h"
        }
    }
}
