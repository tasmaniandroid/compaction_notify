#!/usr/bin/env bash
# compaction_notify — Claude Code statusLine command.
# Reads the statusLine JSON on stdin and prints a one-line context meter +
# countdown to auto-compaction, e.g.:   ctx 84% ▓▓▓▓▓▓▓░ ~3t · +12k
#
# It is the single source of truth: it also maintains a per-session token
# history (for the rate / turns-left estimate) and writes a state cache that
# the Stop hook reads to decide when to warn.
#
# MUST NOT fail the status line: everything is guarded; on any error it prints a
# minimal line and exits 0.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh" 2>/dev/null || { echo "ctx —"; exit 0; }

input="$(cat 2>/dev/null)"

# --- Parse the statusLine JSON (fields per CC 2.1.311 docs). ---
if command -v jq >/dev/null 2>&1; then
  # One field per line (NOT tab-split: tab is IFS-whitespace, so consecutive
  # tabs collapse and an empty field would shift the others along).
  { IFS= read -r SID; IFS= read -r WIN; IFS= read -r CUR
    IFS= read -r MODEL; IFS= read -r SNAME; IFS= read -r PDIR; } < <(
    printf '%s' "$input" | jq -r '
      (.session_id // "unknown"),
      (.context_window.context_window_size // 0),
      (.context_window.total_input_tokens // 0),
      (.model.id // "?"),
      (.session_name // ""),
      (.workspace.project_dir // .cwd // "")' 2>/dev/null
  )
fi
SID="${SID:-unknown}"; WIN="${WIN:-0}"; CUR="${CUR:-0}"; MODEL="${MODEL:-?}"
SNAME="${SNAME:-}"; PDIR="${PDIR:-}"

# Human label for notifications so concurrent sessions are tellable apart:
# session name if set, else the project folder, plus a short session id.
_short="${SID:0:8}"
_base=""; [ -n "$PDIR" ] && _base="$(basename -- "$PDIR" 2>/dev/null)"
if   [ -n "$SNAME" ]; then LABEL="$SNAME ($_short)"
elif [ -n "$_base" ] && [ "$_base" != "/" ]; then LABEL="$_base ($_short)"
else LABEL="$_short"; fi

# Before the first model response there is no usable context figure.
case "$WIN" in ''|*[!0-9]*) WIN=0;; esac
case "$CUR" in ''|*[!0-9]*) CUR=0;; esac
if [ "$WIN" -le 0 ] || [ "$CUR" -le 0 ]; then
  echo "ctx —"
  exit 0
fi

TT="$(cmn_trigger_tokens "$WIN")"
PCT="$(cmn_pct "$CUR" "$TT")"

hist="$(cmn_hist_file "$SID")"
prev=0
if [ -f "$hist" ]; then
  prev="$(tail -n1 "$hist" 2>/dev/null | cut -f2)"
  case "$prev" in ''|*[!0-9]*) prev=0;; esac
fi

# Detect a compaction (context dropped sharply) -> reset history + warning state.
if [ "$prev" -gt 0 ] && awk -v c="$CUR" -v p="$prev" 'BEGIN{exit !(c < p*0.6)}'; then
  : > "$hist" 2>/dev/null || true
  rm -f "$(cmn_fired_file "$SID")" "$(cmn_jumped_file "$SID")" 2>/dev/null || true
  prev=0
fi

# Append this turn's reading (only when the token count actually changed).
if [ "$CUR" != "$prev" ]; then
  printf '%s\t%s\n' "$(date +%s)" "$CUR" >> "$hist" 2>/dev/null || true
fi

# Rate = median of recent POSITIVE per-turn deltas (robust to one-off spikes).
rate=0
if [ -f "$hist" ]; then
  mapfile -t _D < <(awk -F'\t' 'NR>1{d=$2-p; if(d>0) print d} {p=$2}' "$hist" 2>/dev/null \
                    | tail -n "$CMN_HISTORY_WINDOW" | sort -n)
  _n=${#_D[@]}
  if [ "$_n" -gt 0 ]; then
    _mid=$((_n/2))
    if [ $((_n%2)) -eq 1 ]; then rate="${_D[$_mid]}"
    else rate=$(( (${_D[$((_mid-1))]} + ${_D[$_mid]}) / 2 )); fi
  fi
fi

# Last-turn delta.
last_delta=0
if [ "$prev" -gt 0 ]; then last_delta=$((CUR - prev)); fi

# --- Sudden-jump ping ---
# Fire the moment a single reading grows by >= CMN_JUMP_TOKENS AND the remaining
# runway is <= CMN_JUMP_LOOKAHEAD such jumps (i.e. one/two more would compact).
# Self-scaling: stays silent when there is ample headroom. Debounced so sustained
# growth pings at most once per jump-sized advance.
if [ "${CMN_JUMP_LOOKAHEAD:-0}" -gt 0 ] 2>/dev/null && [ "$last_delta" -ge "$CMN_JUMP_TOKENS" ]; then
  remaining=$((TT - CUR))
  [ "$remaining" -lt 0 ] && remaining=0
  if [ "$remaining" -le $((CMN_JUMP_LOOKAHEAD * last_delta)) ]; then
    jf="$(cmn_jumped_file "$SID")"
    last_jumped=0
    if [ -f "$jf" ]; then
      last_jumped="$(cat "$jf" 2>/dev/null)"; case "$last_jumped" in ''|*[!0-9]*) last_jumped=0;; esac
    fi
    if [ $((CUR - last_jumped)) -ge "$CMN_JUMP_TOKENS" ]; then
      cmn_notify critical "⚠ ${LABEL}: +$(cmn_fmt_k "$last_delta") in one step → ${PCT}%" \
        "$LABEL context jumped to ${PCT}% ($(cmn_fmt_k "$CUR")/$(cmn_fmt_k "$TT")). A couple more like that hits compaction — consider /compact now."
      printf '%s\n' "$CUR" > "$jf" 2>/dev/null || true
    fi
  fi
fi

# Turns remaining to the trigger.
if [ "$rate" -gt 0 ]; then
  turns="$(awk -v tt="$TT" -v c="$CUR" -v r="$rate" 'BEGIN{ t=(tt-c)/r; if(t<0)t=0; printf "%d", t }')"
  if [ "$turns" -gt 99 ]; then turns_s=">99t"; else turns_s="~${turns}t"; fi
else
  turns_s="~?t"
fi

# --- Render ---
fill="$(awk -v p="$PCT" -v w="$CMN_BAR_WIDTH" 'BEGIN{f=int(p/100.0*w+0.5); if(f<0)f=0; if(f>w)f=w; print f}')"
bar=""
i=0
while [ "$i" -lt "$CMN_BAR_WIDTH" ]; do
  if [ "$i" -lt "$fill" ]; then bar="${bar}▓"; else bar="${bar}░"; fi
  i=$((i+1))
done

delta_s=""
if [ "$last_delta" -ne 0 ]; then
  sign="+"; [ "$last_delta" -lt 0 ] && sign=""
  delta_s=" · ${sign}$(cmn_fmt_k "$last_delta")"
fi

col=""; rst=""
if [ "$CMN_COLOR" = "1" ]; then
  rst=$'\033[0m'
  if   [ "$PCT" -ge 90 ]; then col=$'\033[31m'   # red
  elif [ "$PCT" -ge 75 ]; then col=$'\033[33m'   # yellow
  else col=$'\033[32m'; fi                        # green
fi

printf '%sctx %d%% %s %s%s%s\n' "$col" "$PCT" "$bar" "$turns_s" "$delta_s" "$rst"

# --- Cache state for the Stop hook (sourced as shell). ---
{
  printf 'CMN_SID=%q\n'    "$SID"
  printf 'CMN_LABEL=%q\n'  "$LABEL"
  printf 'CMN_WIN=%s\n'    "$WIN"
  printf 'CMN_CUR=%s\n'    "$CUR"
  printf 'CMN_TT=%s\n'     "$TT"
  printf 'CMN_PCT=%s\n'    "$PCT"
  printf 'CMN_TURNS=%s\n'  "${turns:-}"
  printf 'CMN_RATE=%s\n'   "$rate"
  printf 'CMN_LAST_DELTA=%s\n' "$last_delta"
  printf 'CMN_TS=%s\n'     "$(date +%s)"
} > "$(cmn_state_file "$SID")" 2>/dev/null || true

exit 0
