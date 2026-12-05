#!/usr/bin/env bash
# compaction_notify — uninstaller. Removes our statusLine and Stop hook from
# ~/.claude/settings.json, leaving every other setting and hook intact.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETTINGS="${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}"
SL="$HERE/statusline.sh"
SH="$HERE/stop-hook.sh"

command -v jq >/dev/null 2>&1 || { echo "uninstall: jq is required" >&2; exit 1; }
[ -f "$SETTINGS" ] || { echo "uninstall: no $SETTINGS; nothing to do"; exit 0; }
jq -e . "$SETTINGS" >/dev/null 2>&1 || { echo "uninstall: $SETTINGS is not valid JSON; aborting" >&2; exit 1; }

backup="$SETTINGS.bak.$(date +%Y%m%d%H%M%S)"
cp -p "$SETTINGS" "$backup"

tmp="$(mktemp)"
jq --arg sl "$SL" --arg sh "$SH" '
  # Remove our statusLine only if it is ours.
  (if (.statusLine.command // "") == $sl then del(.statusLine) else . end)
  # Drop our Stop entry; remove the Stop key if it becomes empty.
  | ( if (.hooks.Stop | type) == "array"
      then .hooks.Stop |= map(select((.hooks[0].command // "") != $sh))
      else . end )
  | ( if (.hooks.Stop? | (type == "array" and length == 0)) then del(.hooks.Stop) else . end )
  | ( if (.hooks? | (type == "object" and length == 0)) then del(.hooks) else . end )
' "$SETTINGS" > "$tmp"

jq -e . "$tmp" >/dev/null 2>&1 || { echo "uninstall: produced invalid JSON; left $SETTINGS untouched" >&2; rm -f "$tmp"; exit 1; }
mv "$tmp" "$SETTINGS"

# Remove the compaction-check symlink if it points at ours.
BINDIR="$HOME/.local/bin"
if [ -L "$BINDIR/compaction-check" ] && \
   [ "$(readlink -f "$BINDIR/compaction-check" 2>/dev/null)" = "$(readlink -f "$HERE/compaction-check" 2>/dev/null)" ]; then
  rm -f "$BINDIR/compaction-check" && echo "removed $BINDIR/compaction-check"
fi

echo "removed compaction_notify from $SETTINGS (backup: $backup)"
echo "note: per-session cache under ${CMN_STATE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/compaction_notify} and your config were left in place."
