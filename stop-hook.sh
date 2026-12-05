#!/usr/bin/env bash
# compaction_notify — Claude Code Stop hook.
# Fires once per assistant turn. Reads the state cached by statusline.sh for this
# session and sends a desktop notification when context crosses a warning
# threshold (default 75% then 90% toward the assumed auto-compact trigger).
# Debounced: each threshold pings at most once per "climb"; it re-arms after a
# compaction drops the context back down.
#
# The Stop payload itself carries NO token data, so we rely on the statusLine
# state file (one source of truth). Being at most one turn stale is harmless at
# these thresholds. Always exits 0 (never blocks the turn).
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh" 2>/dev/null || exit 0

input="$(cat 2>/dev/null)"
SID=""
if command -v jq >/dev/null 2>&1; then
  SID="$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)"
fi
[ -n "$SID" ] || exit 0

state="$(cmn_state_file "$SID")"
[ -f "$state" ] || exit 0
# shellcheck disable=SC1090
. "$state" 2>/dev/null || exit 0
PCT="${CMN_PCT:-0}"
case "$PCT" in ''|*[!0-9]*) exit 0;; esac

firedf="$(cmn_fired_file "$SID")"
last_fired=0
if [ -f "$firedf" ]; then
  last_fired="$(cat "$firedf" 2>/dev/null)"
  case "$last_fired" in ''|*[!0-9]*) last_fired=0;; esac
fi

# Ascending-sorted thresholds.
read -r -a THRS <<< "$CMN_WARN_THRESHOLDS"
IFS=$'\n' THRS=($(printf '%s\n' "${THRS[@]}" | sort -n)); unset IFS
min_thr="${THRS[0]:-75}"

# Re-arm after a compaction / drop below the lowest threshold.
if [ "$PCT" -lt "$min_thr" ]; then
  [ "$last_fired" -ne 0 ] && printf '0\n' > "$firedf" 2>/dev/null
  exit 0
fi

# Find the highest threshold now crossed that we haven't already fired.
target=0
for t in "${THRS[@]}"; do
  case "$t" in ''|*[!0-9]*) continue;; esac
  if [ "$PCT" -ge "$t" ] && [ "$t" -gt "$last_fired" ]; then target="$t"; fi
done
[ "$target" -gt 0 ] || exit 0

# Compose the message.
turns="${CMN_TURNS:-}"
if [ -n "$turns" ] && [ "$turns" -ge 0 ] 2>/dev/null; then
  runway="~${turns} turn(s)"
else
  runway="soon"
fi
label="${CMN_LABEL:-$SID}"
title="${label}: context ${PCT}%"
body="${label} is at ${PCT}% of the compaction point — ${runway} of runway. Consider /compact at a clean breakpoint."

urgency="normal"
[ "$target" -ge 90 ] && urgency="critical"

cmn_notify "$urgency" "$title" "$body"
printf '%s\n' "$target" > "$firedf" 2>/dev/null || true
exit 0
