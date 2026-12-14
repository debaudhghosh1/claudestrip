import AppKit

/// Owns what's on the Touch Bar. Two layouts:
///
///   idle:        [esc] [✳ 1:12] [5H ▰▰▱ 42%] [WEEK ▰▱▱ 18%] [ctx 184k] [/compact] [▲ ▼]
///                [‹ commands, scrollable ›] [2 waiting] [‹]
///   permission:  [esc] [✳] [Bash: git push]  [Allow Once] [Always Allow] [Reject]
///
/// esc shows only on Macs whose Esc key is on the Touch Bar, which hides it
/// under a system-modal bar; the timer, /compact and the waiting count only
/// when they apply. Presented over every app via SystemModalTouchBar.
final class TouchBarController: NSObject, NSTouchBarDelegate {
    /// How many history commands to offer, after your pinned ones.
    private static let historyCommandLimit = 12
    /// From this far toward auto-compact, offer /compact.
    private static let compactOfferPercentage = 75.0
    /// Between the system's small and large fixed spaces.
    private static let gapWidth: CGFloat = 10

    /// 2016–2019 Touch Bar MacBook Pros (MacBookPro13,x–15,x) have Esc on the
    /// Touch Bar; every later model has a physical Esc key.
    private static let escKeyIsOnTouchBar: Bool = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let modelName = String(cString: model)
        return ["MacBookPro13,", "MacBookPro14,", "MacBookPro15,"].contains { modelName.hasPrefix($0) }
    }()

    /// Called when you tap ‹ to get the normal Touch Bar back for a while.
    var onHandBackToSystem: (() -> Void)?
    /// Called when you answer a permission prompt from the Touch Bar.
    var onPermissionAnswered: (() -> Void)?
    /// Called when you tap the waiting count.
    var onShowWaitingSession: (() -> Void)?

    private let config: Config
    private let usageTracker: UsageTracker
    private var presentedBar: NSTouchBar?
    private var mode: TouchBarMode = .idle
    /// The idle bar's items as presented, to rebuild it when they change.
    private var presentedIdleItems: [NSTouchBarItem.Identifier] = []
    /// Kept here because the strip's view holds it only weakly.
    private var commandStrip = CommandStrip(commands: [])

    private var contextUsedPercentage: Double?
    private var workingSince: Date?
    private var fiveHourWindow: RateLimitWindow?
    private var sevenDayWindow: RateLimitWindow?
    private var waitingSessionCount = 0
    private var waitingIncludesPermission = false

    private var contextLabel: NSTextField?
    private var usageLabel: NSTextField?
    private var workingTimerLabel: NSTextField?
    private let fiveHourGauge = RateLimitGaugeView(title: "5H")
    private let weeklyGauge = RateLimitGaugeView(title: "WEEK")
    private var workingTimer: Timer?
    private var rateLimitRefreshTimer: Timer?

    init(config: Config, usageTracker: UsageTracker) {
        self.config = config
        self.usageTracker = usageTracker
        super.init()
        usageTracker.onUpdate = { [weak self] in
            self?.contextLabel?.stringValue = usageTracker.contextSummary
            self?.usageLabel?.stringValue = usageTracker.tokenSummary
        }
        // Keeps the reset countdowns current between updates.
        rateLimitRefreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refreshRateLimitGauges()
        }
    }

    // MARK: - State from the followed session

    /// How far the followed session is toward auto-compact, nil if not known yet.
    func updateContextUsedPercentage(_ percentage: Double?) {
        contextUsedPercentage = percentage
        contextLabel?.textColor = .contextFullness(percentage)
        rebuildIfLayoutChanged()
    }

    /// When the followed session's turn started, or nil while it's idle.
    func updateWorkingSince(_ start: Date?) {
        guard start != workingSince else { return }
        workingSince = start
        workingTimer?.invalidate()
        workingTimer = start.map { _ in
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                self?.refreshWorkingTimer()
            }
        }
        refreshWorkingTimer()
        rebuildIfLayoutChanged()
    }

    /// e.g. "0:42" or "1:02:03" since the turn started.
    private func refreshWorkingTimer() {
        guard let workingSince else { return }
        let seconds = max(0, Int(Date().timeIntervalSince(workingSince)))
        workingTimerLabel?.stringValue = seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Other sessions that need you; `includesPermission` when any of them
    /// waits for a permission.
    func updateWaitingSessions(count: Int, includesPermission: Bool) {
        guard count != waitingSessionCount || includesPermission != waitingIncludesPermission else { return }
        waitingSessionCount = count
        waitingIncludesPermission = includesPermission
        // Its text and colour are set when it's made, so a change on the bar
        // means a rebuild.
        if presentedIdleItems.contains(.waitingSessions) {
            rebuildIdleBar()
        } else {
            rebuildIfLayoutChanged()
        }
    }

    // MARK: - Rate limits

    func updateRateLimits(_ update: StatusLineUpdate) {
        fiveHourWindow = RateLimitWindow.fresher(fiveHourWindow, update.fiveHour)
        sevenDayWindow = RateLimitWindow.fresher(sevenDayWindow, update.sevenDay)
        refreshRateLimitGauges()
    }

    private func refreshRateLimitGauges() {
        fiveHourGauge.update(fiveHourWindow)
        weeklyGauge.update(sevenDayWindow)
        rebuildIfLayoutChanged()
    }

    // MARK: - Layout

    /// The idle bar's items for the current state. A limit gauge goes once
    /// its window has reset; the command strip takes whatever width is left.
    private func idleItems() -> [NSTouchBarItem.Identifier] {
        var items: [NSTouchBarItem.Identifier] = Self.escKeyIsOnTouchBar ? [.escKey] : []
        items.append(.claudeLogo)
        if workingSince != nil { items.append(.workingTimer) }
        if fiveHourWindow?.hasReset == false { items.append(.fiveHourLimit) }
        if sevenDayWindow?.hasReset == false { items.append(.weeklyLimit) }
        if config.showUsage {
            items += [.fixedSpaceSmall, .context]
            if (contextUsedPercentage ?? 0) >= Self.compactOfferPercentage { items.append(.compactContext) }
            items += [.tokensGap, .usage]
        }
        items.append(.commandsGap)
        items.append(commandStrip.commands.isEmpty ? .flexibleSpace : .commandStrip)
        if waitingSessionCount > 0 { items.append(.waitingSessions) }
        items.append(.handBackToSystem)
        return items
    }

    /// Re-presents the idle bar when an item should appear or go.
    private func rebuildIfLayoutChanged() {
        guard idleItems() != presentedIdleItems else { return }
        rebuildIdleBar()
    }

    private func rebuildIdleBar() {
        guard mode == .idle, presentedBar != nil else { return }
        dismiss()
        show(.idle)
    }

    // MARK: - Presenting

    func show(_ mode: TouchBarMode) {
        // Re-presenting an identical bar makes it flicker; skip if unchanged.
        if presentedBar != nil && mode == self.mode { return }
        self.mode = mode
        dismiss()

        let bar = NSTouchBar()
        bar.delegate = self
        switch mode {
        case .idle:
            commandStrip = CommandStrip(commands: CommandHistory.commands(pinned: config.pinnedCommands,
                                                                         limit: Self.historyCommandLimit))
            presentedIdleItems = idleItems()
            bar.defaultItemIdentifiers = presentedIdleItems
        case .permission:
            bar.defaultItemIdentifiers = (Self.escKeyIsOnTouchBar ? [.escKey] : []) + [
                .claudeLogo, .permissionRequest, .flexibleSpace,
                .allowOnce, .alwaysAllow, .reject,
            ]
        }

        SystemModalTouchBar.present(bar)
        presentedBar = bar
    }

    func dismiss() {
        guard let presentedBar else { return }
        SystemModalTouchBar.dismiss(presentedBar)
        self.presentedBar = nil
    }

    // MARK: - NSTouchBarDelegate

    func touchBar(_ touchBar: NSTouchBar,
                  makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: identifier)
        switch identifier {
        case .escKey:
            item.view = NSButton(title: "esc", target: self, action: #selector(pressEscape))

        case .claudeLogo:
            // The SVG carries its own terracotta: the Touch Bar ignores tints.
            let logo = Bundle.main.url(forResource: "ClaudeLogo", withExtension: "svg")
                .flatMap { NSImage(contentsOf: $0) }
            let logoView = NSImageView(image: logo ?? NSImage())
            logoView.imageScaling = .scaleProportionallyUpOrDown
            // Wider than the 22pt image, so it sits centred off the bar's edge.
            logoView.widthAnchor.constraint(equalToConstant: 40).isActive = true
            logoView.heightAnchor.constraint(equalToConstant: 22).isActive = true
            item.view = logoView

        case .workingTimer:
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
            label.textColor = .claudeTerracotta
            workingTimerLabel = label
            refreshWorkingTimer()
            item.view = label

        case .fiveHourLimit:
            item.view = fiveHourGauge
            item.visibilityPriority = .high

        case .weeklyLimit:
            item.view = weeklyGauge
            item.visibilityPriority = .high

        case .context:
            let label = NSTextField(labelWithString: usageTracker.contextSummary)
            label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            label.textColor = .contextFullness(contextUsedPercentage)
            contextLabel = label
            item.view = label

        case .compactContext:
            item.view = NSButton(title: "/compact", target: self, action: #selector(compactContext))

        case .tokensGap, .commandsGap:
            let gap = NSView()
            gap.widthAnchor.constraint(equalToConstant: Self.gapWidth).isActive = true
            item.view = gap

        case .usage:
            let label = NSTextField(labelWithString: usageTracker.tokenSummary)
            label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            label.textColor = .secondaryLabelColor
            usageLabel = label
            item.view = label
            // The first to go when space runs out.
            item.visibilityPriority = .low

        case .commandStrip:
            item.view = commandStrip.makeScrubber()
            item.visibilityPriority = .high

        case .waitingSessions:
            let button = NSButton(title: "\(waitingSessionCount) waiting", target: self, action: #selector(showWaitingSession))
            if waitingIncludesPermission {
                button.bezelColor = NSColor.systemOrange.withAlphaComponent(0.6)
            }
            item.view = button

        case .handBackToSystem:
            item.view = NSButton(title: "‹", target: self, action: #selector(handBackToSystem))

        case .permissionRequest:
            guard case let .permission(request) = mode else { return nil }
            let label = NSTextField(labelWithString: request)
            label.lineBreakMode = .byTruncatingTail
            label.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
            // A long command truncates instead of pushing the buttons off.
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 520).isActive = true
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            item.view = label

        case .allowOnce:
            item.view = NSButton(title: "Allow Once", target: self, action: #selector(allowOnce))

        case .alwaysAllow:
            item.view = NSButton(title: "Always Allow", target: self, action: #selector(alwaysAllow))

        case .reject:
            let button = NSButton(title: "Reject", target: self, action: #selector(reject))
            button.bezelColor = NSColor(srgbRed: 0.45, green: 0.15, blue: 0.12, alpha: 1)
            item.view = button

        default:
            return nil
        }
        return item
    }

    // MARK: - Button actions
    // Claude Code's prompts are keyboard-driven, so each button presses the
    // matching keys in the frontmost terminal.

    @objc private func pressEscape() {
        KeySender.tap(KeySender.escape)
    }

    @objc private func compactContext() {
        KeySender.type("/compact", pressReturn: true)
    }

    @objc private func showWaitingSession() {
        onShowWaitingSession?()
    }

    @objc private func handBackToSystem() {
        dismiss()
        onHandBackToSystem?()
    }

    @objc private func allowOnce() {
        KeySender.type("1")
        finishPermissionPrompt()
    }

    @objc private func alwaysAllow() {
        KeySender.type("2")
        finishPermissionPrompt()
    }

    @objc private func reject() {
        KeySender.tap(KeySender.escape)
        finishPermissionPrompt()
    }

    private func finishPermissionPrompt() {
        onPermissionAnswered?()
        show(.idle)
    }
}
