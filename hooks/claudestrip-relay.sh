#!/bin/bash
# Relays a Claude Code hook payload (JSON on stdin) to the ClaudeStrip app's
# unix socket. Exits 0 no matter what — a missing or stopped ClaudeStrip
# should never break your Claude Code session.
SOCKET="$HOME/.claudestrip/claudestrip.sock"

if [ -S "$SOCKET" ]; then
  /usr/bin/nc -U -w 1 "$SOCKET" 2>/dev/null
else
  cat > /dev/null
fi

exit 0
