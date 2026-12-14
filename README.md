# ClaudeStrip ✳

**A live Claude Code panel on your MacBook's Touch Bar.**

While a Claude Code session runs in the terminal in front, the Touch Bar
shows that session: your plan limits, how full its context is, how long
it has been working, and your own most-used commands.

```
┌───┬──────┬───────────────────┬─────────────────────┬──────────┬──────────┬──────────────┬─────────────────────────┬───────────┬───┐
│ ✳ │ 1:12 │ 5H ▰▰▱ 42% ↻ 2h09m │ WEEK ▰▱▱ 18% ↻ 3d2h │ ctx 184k │ /compact │ ▲ 33.1M ▼ 2k │ ‹ /resume /btw /usage › │ 1 waiting │ ‹ │
└───┴──────┴───────────────────┴─────────────────────┴──────────┴──────────┴──────────────┴─────────────────────────┴───────────┴───┘
```

When Claude asks for permission, the bar says what for and takes the answer:

```
┌───┬──────────────────────────────┬────────────┬──────────────┬────────┐
│ ✳ │ Bash: git push origin main   │ Allow Once │ Always Allow │ Reject │
└───┴──────────────────────────────┴────────────┴──────────────┴────────┘
```

Switch to any other app and the normal Touch Bar comes back.

## What's on the bar

| Item | What it shows |
|---|---|
| Working timer | How long the current turn has run. Only while Claude works. |
| `5H` and `WEEK` | Share of the 5-hour and weekly plan limits used, with time to reset; red from 80%. Subscription plans only. A gauge goes once its window resets. |
| `ctx` | Tokens in the conversation now: green, then yellow from 50%, orange from 75% and red from 90% of the way to auto-compact. Grey until Claude Code first reports it. |
| `/compact` | Appears from 75% of the way to auto-compact; types the command. |
| `▲ ▼` | The session's input and output token totals. The first item dropped when space runs out. |
| Command strip | Your most-used slash commands from `~/.claude/history.jsonl`, swipeable. Ones you usually give arguments (`/btw …`) are typed and left for you to finish; the rest run on tap. |
| `N waiting` | Other sessions that finished since you were last in their app; orange if one waits for a permission. Tap to bring its app to the front. |
| `‹` | Hands the Touch Bar back to macOS (brightness, volume) until Claude next needs you. |
| `esc` | Only on 2016–2019 models, whose Esc key lives on the Touch Bar. |

The bar follows the session in the tab or window you're looking at: cmux
names its focused surface, Terminal its selected tab, and other apps
(IntelliJ included) the focused window's project folder.

## Requirements

- A MacBook Pro with a Touch Bar, macOS 12 or later
- [Claude Code](https://code.claude.com)
- Xcode Command Line Tools (`xcode-select --install`) to build

## Install

```sh
make install
```

The installer:

1. builds `ClaudeStrip.app`, downloading the Claude symbol from Wikimedia
   Commons on the first build (offline, the bar shows no logo), and copies
   it to `~/Applications`
2. copies the relay script to `~/.claudestrip` and registers it in
   `~/.claude/settings.json` for the SessionStart, SessionEnd,
   Notification, Stop, UserPromptSubmit, PermissionRequest and PostToolUse
   hooks, and as the status line if you have none (your own hooks are kept)
3. writes a starter config to `~/.claudestrip/config.json`

On first launch macOS asks for **Accessibility** access, which ClaudeStrip
needs to type into your terminal and to read IntelliJ's window title.
Approve it in System Settings → Privacy & Security → Accessibility. Each
rebuild is signed ad hoc and looks like a new app to macOS, so after
`make install` remove ClaudeStrip from that list and add it again.

## How it works

```
claude ──hooks + status line──▶ claudestrip-relay.sh ──unix socket──▶ ClaudeStrip.app ──▶ Touch Bar
   │                                                                     ▲      │
   └── ~/.claude/sessions, transcripts, history.jsonl ───────────────────┘      └──keystrokes──▶ terminal
```

- **Hooks** say when a prompt starts, a permission is asked, a tool runs
  and a turn ends. The relay passes their JSON to the app's socket and is a
  no-op when the app isn't running, so sessions are never affected.
- **The status line** is the only place Claude Code gives the plan limits
  and context fullness, so the relay is also the status-line command (it
  prints nothing).
- **`~/.claude/sessions/<pid>.json`** lists every running session with
  whether it's busy. ClaudeStrip re-reads it every 2 seconds and walks each
  process up to the app it runs in.
- **Buttons press keys** in the frontmost app (`1` allow once, `2` always
  allow, Escape reject), because Claude Code's prompts are keyboard-driven.

### Source layout

| File | Role |
|---|---|
| `AppDelegate` | Socket, polling, focus checks; decides when the bar is up |
| `SessionTracker` | Live sessions, which one to follow, which are waiting |
| `RunningSessions` · `FocusedSession` | Find sessions on disk; ask the front app which tab has focus |
| `TouchBarController` | Both layouts and every item |
| `CommandStrip` · `CommandHistory` | The swipeable strip and its ranking |
| `RateLimitGaugeView` | One limit gauge |
| `UsageTracker` | Token totals and context size from the transcript |
| `HookEvent` · `StatusLineUpdate` | The relay's two payloads |
| `SystemModalTouchBar` | Presents the bar over any app |

`SystemModalTouchBar` is the one use of private API: Apple has no public
way for a background app to present on the Touch Bar, so it calls the
AppKit class methods every Touch Bar customizer uses, looked up at runtime.
If macOS removes them, ClaudeStrip shows nothing rather than crashing.

## Configuration

`~/.claudestrip/config.json`, every key optional:

```json
{
  "pinnedCommands": ["/code-review"],
  "showUsage": true,
  "terminalBundleIDs": ["com.cmuxterm.app", "com.jetbrains.intellij", "com.apple.Terminal"]
}
```

- `pinnedCommands` go before your most-used ones in the strip.
- `showUsage: false` hides `ctx`, `/compact` and the token totals.
- `terminalBundleIDs` replaces the built-in list of apps the bar takes
  over in, so list every one you use.

Restart ClaudeStrip after editing (menu bar ✳ → Quit, then reopen).

## Known limits

- If you already had a status-line command, the installer leaves it, and
  the limits and context colour stay empty until your script also pipes
  its stdin to `~/.claudestrip/claudestrip-relay.sh`.
- Several sessions in one IntelliJ project window can't be told apart (its
  title names only the project), so the most recently active one shows.
- Terminal asks once whether ClaudeStrip may read its selected tab.
- `~/.claude/sessions` is undocumented. If Claude Code changes it, sessions
  appear only after their next prompt.
- The `▲` total counts every request's input, cache reads included, so it
  climbs far faster than billed tokens.

## Uninstall

```sh
rm -rf ~/Applications/ClaudeStrip.app ~/.claudestrip
```

Then remove the `claudestrip-relay.sh` entries from `hooks` and
`statusLine` in `~/.claude/settings.json`.

## License

MIT, see [LICENSE](LICENSE).
