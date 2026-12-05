# Pre-compaction checkpoint protocol (for autonomous / overnight agents)

Compaction is **amnesia**: it replaces the live context with a lossy summary.
It cannot be stopped from inside the run, but with a little runway an agent can
make sure **nothing that matters dies with the context**. This is the drill to
run the moment `compaction-check` trips (exit 1) — or any time you cross ~85%.

## The gate

Call this once per loop iteration, exactly like `plan-usage --check`:

```bash
~/tools/compaction_notify/compaction-check
case $? in
  0) : ;;                      # OK — keep working
  1) run_checkpoint_drill ;;   # CHECKPOINT NOW
  2) : ;;                      # UNKNOWN (no/stale state) — note it, keep going
esac
```

Exit **0 = OK**, **1 = CHECKPOINT NOW** (≥ threshold, default 85%), **2 = UNKNOWN**
(statusline hasn't run / state stale — not a stop on its own).

## The drill (do these BEFORE auto-compact fires, ~96% on CC 2.1.311)

Order matters — durable first, cheap-to-redo last:

1. **Flush memory.** Write/append what the summary would lose: the current
   hypothesis, the next concrete step, dead-ends already ruled out, exact
   addresses/offsets/handles in play. Memory survives compaction; context does not.
2. **Commit work-in-progress.** `git add -A && git commit` (a WIP commit is fine
   — it is recoverable; an uncommitted edit buried under a summary is not).
3. **Quiesce live/stateful connections to a known-resumable state.** A debugger,
   JTAG/SWD, serial console, `fm3-tool` lock, GhidraMCP session, an open REPL —
   bring it to a safe, documented point and **write down how to re-attach**
   (target state, breakpoints set, what you were about to do). After compaction
   you will not remember the live handle; the note is your only way back.
4. **Drop a breadcrumb/handover note** naming the thread: what you were doing,
   where you are, what is next — so the post-compaction you (or the next agent)
   resumes the *hunt*, not a cold summary.
5. **Then `/compact` at this clean break** (user action — the agent cannot invoke
   it). A user-timed `/compact <focus>` preserves the active thread far better
   than an auto-compaction. If no one is at the keyboard, auto-compact will fire
   near the full window — but steps 1–4 mean it is survivable.

## Why early matters

A single huge tool result can jump the context tens of thousands of tokens in
one step (the meter's `+Nk` / the jump ping). Don't wait for 95% — when the gate
trips at 85% you still have the runway to do steps 1–4 deliberately. At 95% a
single big read can compact you mid-drill.

## Tuning

`CMN_CHECK_PCT` (default 85) sets the gate threshold; `CMN_CHECK_STALE` (default
600s) when state counts as stale. Set in `~/.config/compaction_notify/config`.
