import AppKit

extension NSTouchBarItem.Identifier {
    static let escKey = Self("dev.claudestrip.esc")
    static let claudeLogo = Self("dev.claudestrip.logo")
    static let workingTimer = Self("dev.claudestrip.working-timer")
    static let fiveHourLimit = Self("dev.claudestrip.limit.five-hour")
    static let weeklyLimit = Self("dev.claudestrip.limit.weekly")
    static let context = Self("dev.claudestrip.context")
    static let compactContext = Self("dev.claudestrip.compact")
    static let tokensGap = Self("dev.claudestrip.gap.tokens")
    static let usage = Self("dev.claudestrip.usage")
    static let commandsGap = Self("dev.claudestrip.gap.commands")
    static let commandStrip = Self("dev.claudestrip.commands")
    static let waitingSessions = Self("dev.claudestrip.waiting-sessions")
    static let handBackToSystem = Self("dev.claudestrip.hand-back")
    static let permissionRequest = Self("dev.claudestrip.permission.request")
    static let allowOnce = Self("dev.claudestrip.permission.allow-once")
    static let alwaysAllow = Self("dev.claudestrip.permission.always-allow")
    static let reject = Self("dev.claudestrip.permission.reject")
}
