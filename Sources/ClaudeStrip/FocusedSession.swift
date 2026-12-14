import AppKit

/// Narrows an app's Claude sessions to the one in its focused tab or window,
/// asking each app the way it allows:
///  - cmux: its CLI names the focused surface, matched to CMUX_SURFACE_ID;
///  - Terminal: AppleScript names the selected tab's terminal device;
///  - any other app, IntelliJ included: the focused window's title, which
///    names the project folder (so a worktree's own window matches its folder).
enum FocusedSession {
    private static let cmuxBundleID = "com.cmuxterm.app"
    private static let terminalBundleID = "com.apple.Terminal"
    /// The cmux CLI talks to the app over a socket; never wait on it longer.
    private static let cmuxTimeout: TimeInterval = 1

    /// The ids of `sessions` (all running in `app`) in its focused tab or
    /// window, or nil when the app can't say. Can take a few hundred
    /// milliseconds: call it off the main thread.
    static func sessionIDs(in app: NSRunningApplication, among sessions: [String: ClaudeSession]) -> Set<String>? {
        switch app.bundleIdentifier {
        case cmuxBundleID:
            guard let surfaceID = focusedCmuxSurfaceID(app: app) else { return nil }
            return Set(sessions.filter { $0.value.cmuxSurfaceID == surfaceID }.keys)
        case terminalBundleID:
            guard let device = selectedTerminalTabDevice() else { return nil }
            return Set(sessions.filter { $0.value.terminalDevice == device }.keys)
        default:
            guard let title = focusedWindowTitle(of: app) else { return nil }
            return sessionIDsByFolder(named: title, among: sessions)
        }
    }

    /// Sessions whose folder name the title contains, preferring the longest
    /// name, so "JPluger-eko" beats "JPluger".
    private static func sessionIDsByFolder(named title: String, among sessions: [String: ClaudeSession]) -> Set<String>? {
        let folderNames = sessions.mapValues { session in
            session.workingDirectory.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        }
        guard let longestMatch = folderNames.values
            .filter({ !$0.isEmpty && title.contains($0) })
            .max(by: { $0.count < $1.count }) else { return nil }
        return Set(folderNames.filter { $0.value == longestMatch }.keys)
    }

    private static func focusedCmuxSurfaceID(app: NSRunningApplication) -> String? {
        guard let cli = app.bundleURL?.appendingPathComponent("Contents/Resources/bin/cmux") else { return nil }
        let process = Process()
        process.executableURL = cli
        process.arguments = ["identify", "--no-caller", "--id-format", "uuids"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        guard (try? process.run()) != nil else { return nil }
        guard finished.wait(timeout: .now() + cmuxTimeout) == .success else {
            process.terminate()
            return nil
        }
        let identity = try? JSONSerialization.jsonObject(with: output.fileHandleForReading.readDataToEndOfFile()) as? [String: Any]
        return (identity?["focused"] as? [String: Any])?["surface_id"] as? String
    }

    /// e.g. "ttys003". The first call asks you to let ClaudeStrip control
    /// Terminal. NSAppleScript only runs safely on the main thread.
    private static func selectedTerminalTabDevice() -> String? {
        DispatchQueue.main.sync {
            let script = NSAppleScript(source: #"tell application "Terminal" to get tty of selected tab of front window"#)
            var error: NSDictionary?
            return script?.executeAndReturnError(&error).stringValue
                .map { URL(fileURLWithPath: $0).lastPathComponent }
        }
    }

    /// Needs the Accessibility permission ClaudeStrip already uses for typing.
    private static func focusedWindowTitle(of app: NSRunningApplication) -> String? {
        let application = AXUIElementCreateApplication(app.processIdentifier)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window else { return nil }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success
        else { return nil }
        return title as? String
    }
}
