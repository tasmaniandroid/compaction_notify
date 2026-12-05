#!/usr/bin/env bash
# compaction_notify — installer. Merges the statusLine command and the Stop hook
# into ~/.claude/settings.json (user scope = every project/session), WITHOUT
# clobbering any existing statusLine or hooks. Idempotent: re-running updates in
# place. Backs up settings.json first. Does NOT touch any compaction setting.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETTINGS="${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}"
SL="$HERE/statusline.sh"
SH="$HERE/stop-hook.sh"
CFG_EXAMPLE="$HERE/config.example"
CFG_DEST="${XDG_CONFIG_HOME:-$HOME/.config}/compaction_notify/config"

command -v jq >/dev/null 2>&1 || { echo "install: jq is required" >&2; exit 1; }
chmod +x "$SL" "$SH" "$HERE/lib.sh" "$HERE/compaction-check" 2>/dev/null || true

mkdir -p "$(dirname "$SETTINGS")"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"

# Validate existing JSON before touching it.
if ! jq -e . "$SETTINGS" >/dev/null 2>&1; then
  echo "install: $SETTINGS is not valid JSON; aborting (fix it first)" >&2
  exit 1
fi

backup="$SETTINGS.bak.$(date +%Y%m%d%H%M%S)"
cp -p "$SETTINGS" "$backup"

tmp="$(mktemp)"
jq --arg sl "$SL" --arg sh "$SH" '
  # statusLine: set our command (overwrites any prior statusLine).
  .statusLine = { "type": "command", "command": $sl }
  # hooks.Stop: drop any previous entry of ours, then append exactly one.
  | .hooks = (.hooks // {})
  | .hooks.Stop = (
      ((.hooks.Stop // []) | map(select((.hooks[0].command // "") != $sh)))
      + [ { "hooks": [ { "type": "command", "command": $sh, "timeout": 10 } ] } ]
    )
' "$SETTINGS" > "$tmp"

jq -e . "$tmp" >/dev/null 2>&1 || { echo "install: produced invalid JSON; left $SETTINGS untouched" >&2; rm -f "$tmp"; exit 1; }
mv "$tmp" "$SETTINGS"

# Seed a user config (only if absent — never overwrite the user's).
if [ ! -f "$CFG_DEST" ] && [ -f "$CFG_EXAMPLE" ]; then
  mkdir -p "$(dirname "$CFG_DEST")"
  cp "$CFG_EXAMPLE" "$CFG_DEST"
  echo "installed default config -> $CFG_DEST"
fi

# Put compaction-check on PATH for autonomous runs (best-effort; additive).
BINDIR="$HOME/.local/bin"
link_note="(skipped — ~/.local/bin unavailable)"
if mkdir -p "$BINDIR" 2>/dev/null && ln -sf "$HERE/compaction-check" "$BINDIR/compaction-check" 2>/dev/null; then
  link_note="$BINDIR/compaction-check"
  case ":$PATH:" in *":$BINDIR:"*) ;; *) link_note="$link_note  (note: ~/.local/bin is not on PATH)";; esac
fi

echo "installed:"
echo "  statusLine     -> $SL"
echo "  Stop hook      -> $SH"
echo "  compaction-check -> $link_note"
echo "  settings       -> $SETTINGS  (backup: $backup)"
echo
echo "Open a new Claude Code session (or run a turn) to see the meter. Existing"
echo "hooks were preserved. To remove: $HERE/uninstall.sh"
echo
if [ -f "$HOME/.claude/CLAUDE.md" ] && grep -q "Context compaction (stay whole across it)" "$HOME/.claude/CLAUDE.md" 2>/dev/null; then
  echo "note: the 'Context compaction' block is already in ~/.claude/CLAUDE.md."
else
  echo "TIP: to make every agent aware of this tool (not just show the meter), add"
  echo "     the 'Context compaction' block from $HERE/README.md to ~/.claude/CLAUDE.md."
fi
