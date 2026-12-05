#!/usr/bin/env bash
# compaction_notify — shared library (paths, config, small numeric helpers).
# Sourced by statusline.sh and stop-hook.sh. No side effects beyond defining
# variables/functions and ensuring the state dir exists.

# ---- Config defaults (override in $XDG_CONFIG_HOME/compaction_notify/config) ----
: "${CMN_TRIGGER_PCT:=0.95}"      # fraction of the window at which auto-compaction is ASSUMED to fire.
                                  # On CC 2.1.311 proactive auto-compact fires ~0.96-0.98 of the window
                                  # (empirically calibrated); 0.95 is deliberately a touch conservative so
                                  # the meter reads 100% slightly BEFORE the real fire.
: "${CMN_WARN_THRESHOLDS:=75 90}" # % (of trigger) at which the Stop hook pings. Space-separated, ascending.
: "${CMN_BAR_WIDTH:=8}"           # characters in the progress bar.
: "${CMN_HISTORY_WINDOW:=6}"      # recent per-turn deltas used for the rate/turns-left estimate.
: "${CMN_COLOR:=1}"               # 1 = ANSI colour in the meter, 0 = plain.
: "${CMN_JUMP_TOKENS:=50000}"     # a single reading that grows by >= this many tokens is a "sudden jump".
: "${CMN_JUMP_LOOKAHEAD:=2}"      # ping on a jump only when <= this many more such jumps would hit the trigger
                                  # (so a big jump stays quiet when there's ample runway). 0 disables the jump ping.

# ---- Paths ----
CMN_STATE_ROOT="${CMN_STATE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/compaction_notify}"
CMN_CONFIG_FILE="${CMN_CONFIG_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/compaction_notify/config}"

# Load user config if present (may override any CMN_* above).
if [ -f "$CMN_CONFIG_FILE" ]; then
  # shellcheck disable=SC1090
  . "$CMN_CONFIG_FILE" 2>/dev/null || true
fi

mkdir -p "$CMN_STATE_ROOT" 2>/dev/null || true

cmn_state_file()   { printf '%s/%s.state'  "$CMN_STATE_ROOT" "$1"; }
cmn_hist_file()    { printf '%s/%s.hist'   "$CMN_STATE_ROOT" "$1"; }
cmn_fired_file()   { printf '%s/%s.fired'  "$CMN_STATE_ROOT" "$1"; }
cmn_jumped_file()  { printf '%s/%s.jumped' "$CMN_STATE_ROOT" "$1"; }

# cmn_notify <urgency> <title> <body> — post a desktop notification, falling back
# to a terminal bell when no display / notify-send is available. Never fails.
cmn_notify() {
  local urg="$1" title="$2" body="$3" ok=0
  if command -v notify-send >/dev/null 2>&1 && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
    notify-send -a "compaction_notify" -u "$urg" "$title" "$body" 2>/dev/null && ok=1
  fi
  [ "$ok" -eq 1 ] || printf '\a' >&2 2>/dev/null || true
}

# cmn_trigger_tokens <window> -> integer token count at which we assume compaction fires.
cmn_trigger_tokens() {
  awk -v w="$1" -v p="$CMN_TRIGGER_PCT" 'BEGIN{ printf "%d", (w*p)+0.5 }'
}

# cmn_pct <current> <trigger_tokens> -> integer percent toward the compaction trigger (0..).
cmn_pct() {
  awk -v c="$1" -v t="$2" 'BEGIN{ if(t<=0){print 0; exit} printf "%d", (c*100.0/t)+0.5 }'
}

# cmn_fmt_k <n> -> human token count, e.g. 1234 -> "1.2k", 12345 -> "12k", 950 -> "950".
cmn_fmt_k() {
  awk -v n="$1" 'BEGIN{
    s=""; if(n<0){s="-"; n=-n}
    if(n<1000){ printf "%s%d", s, n }
    else if(n<10000){ printf "%s%.1fk", s, n/1000 }
    else { printf "%s%dk", s, int(n/1000+0.5) }
  }'
}
