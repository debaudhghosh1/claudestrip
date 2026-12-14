import AppKit

/// Finds the Claude Code sessions running right now, without waiting for
/// their hooks: Claude Code keeps ~/.claude/sessions/<pid>.json for each one
/// (session id, process start, "busy" or "idle" status and since when), and
/// its transcript is ~/.claude/projects/<folder>/<session id>.jsonl.
enum RunningSessions {
    private static let claudeDirectory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude")

    /// `procStart` is written like "Sun Dec 13 19:20:44 2026", in UTC.
    private static let processStartFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter
    }()

    /// Live sessions keyed by session id. A session file whose process has
    /// exited, or whose pid now belongs to another process, is skipped.
    static func discover() -> [String: ClaudeSession] {
        let sessionsDirectory = claudeDirectory.appendingPathComponent("sessions")
        let sessionFiles = (try? FileManager.default.contentsOfDirectory(
            at: sessionsDirectory, includingPropertiesForKeys: nil)) ?? []
        let projectDirectories = (try? FileManager.default.contentsOfDirectory(
            at: claudeDirectory.appendingPathComponent("projects"), includingPropertiesForKeys: nil)) ?? []

        var sessions: [String: ClaudeSession] = [:]
        for sessionFile in sessionFiles where sessionFile.pathExtension == "json" {
            guard let data = try? Data(contentsOf: sessionFile),
                  let record = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let pid = record["pid"] as? Int32,
                  let sessionId = record["sessionId"] as? String,
                  let processStart = (record["procStart"] as? String).flatMap(processStartFormatter.date(from:)),
                  let actualStart = startTime(of: pid),
                  abs(actualStart.timeIntervalSince(processStart)) < 2 else { continue }

            let transcript = projectDirectories
                .map { $0.appendingPathComponent("\(sessionId).jsonl") }
                .first { FileManager.default.fileExists(atPath: $0.path) }
            let updatedAt = Date(timeIntervalSince1970: (record["updatedAt"] as? Double ?? 0) / 1000)
            let statusSince = Date(timeIntervalSince1970: (record["statusUpdatedAt"] as? Double ?? 0) / 1000)
            let isBusy = record["status"] as? String == "busy"
            var session = ClaudeSession(transcriptPath: transcript?.path,
                                        workingDirectory: record["cwd"] as? String,
                                        terminalDevice: terminalDevice(of: pid),
                                        cmuxSurfaceID: environmentValue(named: "CMUX_SURFACE_ID", of: pid),
                                        terminalBundleID: hostAppBundleID(of: pid),
                                        lastActiveAt: updatedAt)
            session.workingSince = isBusy ? statusSince : nil
            session.finishedAt = isBusy ? nil : statusSince
            sessions[sessionId] = session
        }
        return sessions
    }

    private static func startTime(of pid: Int32) -> Date? {
        guard let info = processInfo(of: pid) else { return nil }
        let start = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec))
    }

    /// e.g. "ttys003", or nil for a process without a terminal.
    private static func terminalDevice(of pid: Int32) -> String? {
        guard let device = processInfo(of: pid)?.kp_eproc.e_tdev, device != -1,
              let name = devname(device, S_IFCHR) else { return nil }
        return String(cString: name)
    }

    /// A variable from the process's environment, which follows its
    /// arguments in what the kernel keeps for it (as `ps eww` shows).
    private static func environmentValue(named name: String, of pid: Int32) -> String? {
        var query = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&query, 3, nil, &size, nil, 0) == 0 else { return nil }
        var arguments = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 3, &arguments, &size, nil, 0) == 0 else { return nil }
        let prefix = name + "="
        return arguments[MemoryLayout<Int32>.size..<size]
            .split(separator: 0)
            .lazy
            .compactMap { String(bytes: $0, encoding: .utf8) }
            .first { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
    }

    /// The app the process runs under: the first ancestor that is an app,
    /// e.g. cmux for claude → zsh → login → cmux.
    private static func hostAppBundleID(of pid: Int32) -> String? {
        var ancestor = pid
        while ancestor > 1, let info = processInfo(of: ancestor) {
            if let bundleID = NSRunningApplication(processIdentifier: ancestor)?.bundleIdentifier {
                return bundleID
            }
            ancestor = info.kp_eproc.e_ppid
        }
        return nil
    }

    private static func processInfo(of pid: Int32) -> kinfo_proc? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info
    }
}
