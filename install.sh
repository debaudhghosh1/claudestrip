#!/bin/bash
# ClaudeStrip installer:
#   1. copies the app to ~/Applications
#   2. copies the hook relay script to ~/.claudestrip
#   3. registers the relay in ~/.claude/settings.json (merged, never clobbered)
#   4. writes a starter config if you don't have one
set -euo pipefail
cd "$(dirname "$0")"

APP_SRC="build/ClaudeStrip.app"
APP_DEST="$HOME/Applications/ClaudeStrip.app"
CLAUDESTRIP_DIR="$HOME/.claudestrip"
SETTINGS="$HOME/.claude/settings.json"

if [ ! -d "$APP_SRC" ]; then
  echo "No build found — run 'make' first." >&2
  exit 1
fi

echo "Installing app to $APP_DEST"
mkdir -p "$HOME/Applications" "$CLAUDESTRIP_DIR" "$HOME/.claude"
pkill -x ClaudeStrip 2>/dev/null && sleep 1 || true
rm -rf "$APP_DEST"
cp -R "$APP_SRC" "$APP_DEST"

echo "Installing hook relay to $CLAUDESTRIP_DIR"
cp hooks/claudestrip-relay.sh "$CLAUDESTRIP_DIR/"
chmod +x "$CLAUDESTRIP_DIR/claudestrip-relay.sh"

if [ ! -f "$CLAUDESTRIP_DIR/config.json" ]; then
  echo "Writing starter config to $CLAUDESTRIP_DIR/config.json"
  cat > "$CLAUDESTRIP_DIR/config.json" <<'EOF'
{
  "pinnedCommands": [],
  "showUsage": true
}
EOF
fi

echo "Registering Claude Code hooks in $SETTINGS"
python3 - "$SETTINGS" "$CLAUDESTRIP_DIR/claudestrip-relay.sh" <<'PYEOF'
import json, os, sys

settings_path, relay = sys.argv[1], sys.argv[2]
settings = {}
if os.path.exists(settings_path):
    with open(settings_path) as f:
        settings = json.load(f)

hooks = settings.setdefault("hooks", {})
relay_hook = {"type": "command", "command": relay}

for event in ["SessionStart", "SessionEnd", "Notification", "Stop", "UserPromptSubmit",
              "PermissionRequest", "PostToolUse"]:
    entries = hooks.setdefault(event, [])
    already = any(
        h.get("command") == relay
        for entry in entries
        for h in entry.get("hooks", [])
    )
    if not already:
        entries.append({"hooks": [relay_hook]})

# Claude Code hands the 5-hour and weekly rate limits only to the status-line
# command, so ClaudeStrip needs to be it. Never replace someone's own.
status_line = settings.get("statusLine")
if status_line is None:
    settings["statusLine"] = relay_hook
elif status_line.get("command") != relay:
    print("  note: you already have a statusLine command, so the Touch Bar won't")
    print("        show 5-hour/weekly limits. Pipe its stdin to " + relay + " to enable them.")

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")
print("  hooks registered")
PYEOF

echo
echo "Done! Launching ClaudeStrip…"
open "$APP_DEST"
echo
echo "First-run checklist:"
echo "  • macOS will ask for Accessibility access (needed to press keys"
echo "    in your terminal) — approve it in System Settings."
echo "  • Start a 'claude' session in your terminal; the Touch Bar"
echo "    switches to Claude mode automatically."
