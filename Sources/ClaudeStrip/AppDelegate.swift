import AppKit

/// Wires everything together:
///  - the relay's hook events and status lines arrive over the unix socket
///    and feed the SessionTracker
///  - the Touch Bar takes over only while a terminal is frontmost and at
///    least one Claude Code session is alive ("Claude mode")
///  - a small menu bar item for status and quitting
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// How often to re-read the session files, which say whether each
    /// session is working, and ask the front app which tab has focus.
    private static let sessionPollInterval: TimeInterval = 2

    private let config = Config.load()
    private let usageTracker = UsageTracker()
    private let sessionTracker = SessionTracker()
    private lazy var touchBarController = TouchBarController(config: config, usageTracker: usageTracker)

    private var socketServer: HookSocketServer?
    private var statusItem: NSStatusItem?
    private var sessionPollTimer: Timer?

    private var frontmostBundleID: String?
    /// The sessions in the front app's focused tab or window, nil if unknown.
    private var focusedSessionIDs: Set<String>?
    /// Asking cmux takes a few hundred milliseconds, so focus is checked here.
    private let focusQueue = DispatchQueue(label: "dev.claudestrip.focus")
    private var isCheckingFocus = false
    /// You tapped ‹: leave the normal Touch Bar up until a prompt, permission
    /// request, finished turn or app switch.
    private var isHandedBackToSystem = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpMenuBarItem()
        KeySender.ensureTrusted()
        startSocketServer()

        NSWorkspace.shared.notificationCenter.addObserver(self,
                                                          selector: #selector(frontmostAppChanged(_:)),
                                                          name: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil)
        touchBarController.onHandBackToSystem = { [weak self] in
            self?.isHandedBackToSystem = true
        }
        touchBarController.onPermissionAnswered = { [weak self] in
            self?.sessionTracker.clearFollowedSessionPermission()
        }
        touchBarController.onShowWaitingSession = { [weak self] in
            self?.bringWaitingSessionToFront()
        }

        frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        sessionPollTimer = Timer.scheduledTimer(withTimeInterval: Self.sessionPollInterval, repeats: true) { [weak self] _ in
            self?.pollSessions()
        }
        pollSessions()
    }

    private func startSocketServer() {
        try? FileManager.default.createDirectory(at: Config.directory, withIntermediateDirectories: true)
        let server = HookSocketServer(path: Config.socketPath) { [weak self] payload in
            DispatchQueue.main.async { self?.handleRelayPayload(payload) }
        }
        do {
            try server.start()
            socketServer = server
        } catch {
            NSLog("ClaudeStrip: could not open hook socket — \(error.localizedDescription)")
        }
    }

    private func pollSessions() {
        sessionTracker.discoverRunningSessions()
        refreshFocus()
        refresh()
    }

    // MARK: - Relay payloads

    /// A hook event, or else the status-line JSON with the rate limits and
    /// how full the session's context is.
    private func handleRelayPayload(_ payload: Data) {
        let decoder = JSONDecoder()
        if let event = try? decoder.decode(HookEvent.self, from: payload) {
            if event.name?.bringsBarBack == true {
                isHandedBackToSystem = false
            }
            sessionTracker.apply(event)
        } else if let update = try? decoder.decode(StatusLineUpdate.self, from: payload) {
            touchBarController.updateRateLimits(update)
            if let id = update.sessionId, let percentage = update.contextUsedPercentage {
                sessionTracker.updateContextUsedPercentage(percentage, ofSession: id)
            }
        }
        refresh()
    }

    // MARK: - Focus

    /// Asks the app in front, off the main thread, which of its sessions has
    /// focus. Done on each poll and app switch, not per hook event.
    private func refreshFocus() {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            focusedSessionIDs = nil
            return
        }
        let sessionsInFront = sessionTracker.sessionsRunning(in: app.bundleIdentifier)
        guard sessionsInFront.count > 1 else {
            focusedSessionIDs = nil
            return
        }
        guard !isCheckingFocus else { return }
        isCheckingFocus = true
        focusQueue.async {
            let focused = FocusedSession.sessionIDs(in: app, among: sessionsInFront)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isCheckingFocus = false
                // A switch since asking makes the answer stale.
                guard NSWorkspace.shared.frontmostApplication == app else { return }
                self.focusedSessionIDs = focused
                self.refresh()
            }
        }
    }

    @objc private func frontmostAppChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        frontmostBundleID = app.bundleIdentifier
        isHandedBackToSystem = false
        sessionTracker.discoverRunningSessions()
        refreshFocus()
        // Present afresh on every switch, in case macOS took our bar down.
        touchBarController.dismiss()
        refresh()
    }

    // MARK: - Touch Bar

    /// Puts the followed session, the waiting count and the right layout on
    /// the Touch Bar.
    private func refresh() {
        sessionTracker.markSeen(runningIn: frontmostBundleID)
        let followed = sessionTracker.follow(frontmostBundleID: frontmostBundleID, focusedSessionIDs: focusedSessionIDs)
        touchBarController.updateContextUsedPercentage(followed?.contextUsedPercentage)
        touchBarController.updateWorkingSince(followed?.workingSince)
        if let transcriptPath = followed?.transcriptPath {
            usageTracker.watch(transcriptPath: transcriptPath)
        } else {
            usageTracker.stop()
        }
        let waiting = sessionTracker.waitingSessions()
        touchBarController.updateWaitingSessions(count: waiting.count,
                                                 includesPermission: waiting.contains { $0.pendingPermission != nil })

        let terminalIsFrontmost = frontmostBundleID.map(config.terminalBundleIDs.contains) ?? false
        guard !sessionTracker.sessions.isEmpty, terminalIsFrontmost, !isHandedBackToSystem else {
            touchBarController.dismiss()
            return
        }
        if let request = followed?.pendingPermission {
            touchBarController.show(.permission(request: request))
        } else {
            touchBarController.show(.idle)
        }
    }

    private func bringWaitingSessionToFront() {
        guard let bundleID = sessionTracker.waitingSessions().first?.terminalBundleID else { return }
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.activate()
    }

    // MARK: - Menu bar

    private func setUpMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "✳"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "ClaudeStrip is watching for Claude Code sessions",
                                action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        let configItem = NSMenuItem(title: "Open Config Folder",
                                    action: #selector(openConfigFolder), keyEquivalent: "")
        configItem.target = self
        menu.addItem(configItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit ClaudeStrip",
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    @objc private func openConfigFolder() {
        NSWorkspace.shared.open(Config.directory)
    }
}
