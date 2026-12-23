# compaction_notify

A live **context-compaction countdown** for Claude Code, user-scope (every
project, every session). It turns auto-compaction from a surprise mid-task
"car crash" into a decision you make at a clean breakpoint.

```
ctx 84% ▓▓▓▓▓▓▓░ ~3t · +12k
```

- **84%** — how close the context is to the point auto-compaction fires
  (100% ≈ compaction).
- **▓▓▓▓▓▓▓░** — the same, as a bar (green < 75%, yellow ≥ 75%, red ≥ 90%).
- **~3t** — estimated **turns remaining** before compaction, from the recent
  per-turn growth rate (median, robust to spikes).
- **+12k** — tokens added **last turn** (the early-warning for a single huge
  tool dump that can blow the budget in one step).

At **75%** you get an early desktop ping; at **90%**, an urgent one — so you can
`/compact` at a breakpoint instead of being interrupted. A separate
**sudden-jump ping** fires the instant a single step adds a big chunk (e.g. a
huge tool dump) when you're close enough that another like it would compact —
catching the one-turn blowout the fixed thresholds can miss.

## How it works

Claude Code's `statusLine` command receives the live context size on stdin every
turn (`context_window.total_input_tokens` and `context_window.context_window_size`).
So the meter needs **no transcript parsing** and makes **no API calls**.

- **`statusline.sh`** — the meter. Also the single source of truth: it keeps a
  small per-session token history (for the turns/rate estimate), caches the
  current state for the hook, and fires the **sudden-jump ping** the moment a big
  single-step jump lands near the edge (debounced).
- **`stop-hook.sh`** — runs once per turn (CC `Stop` event); reads the cached
  state and fires `notify-send` when a threshold is crossed. Debounced (each
  threshold pings once per climb; re-arms after a compaction).
- **`lib.sh`** — shared paths/config/math. **`install.sh` / `uninstall.sh`** —
  merge/remove the above in `~/.claude/settings.json` without clobbering other
  settings or hooks.

State lives under `~/.cache/compaction_notify/` (regenerable; git-ignored).

## Install

```bash
~/tools/compaction_notify/install.sh
```

That's the whole install. Needs `jq`. It is idempotent, warn-only, and changes
no compaction setting. The script:

1. backs up `~/.claude/settings.json`;
2. sets the `statusLine` to the meter and appends one `Stop` hook — **keeping any
   hooks you already have**;
3. symlinks `compaction-check` into `~/.local/bin` (for autonomous runs);
4. seeds `~/.config/compaction_notify/config`.

Open a new session (or just take a turn) and the meter appears in your status
line. Remove everything with `~/tools/compaction_notify/uninstall.sh`.

## Deploy elsewhere / hand it to an agent

`install.sh` wires the tool into the environment, but a running agent reads its
standing instructions from `~/.claude/CLAUDE.md` — which lives **outside any
repo**. So to make *every* session aware the tool exists (so an agent reaches for
`compaction-check` and the checkpoint drill on its own, unprompted), add the
block below to `~/.claude/CLAUDE.md` as well. That one step is what turns "a tool
that's installed" into "a habit every agent has."

**Paste-ready prompt to hand another agent:**

> Install `compaction_notify` — a live context-compaction meter + early-warning +
> autonomous checkpoint gate for Claude Code. If it isn't already at
> `~/tools/compaction_notify`, clone it there
> (`git clone https://github.com/tasmaniandroid/compaction_notify.git ~/tools/compaction_notify`).
> Then: (1) run `~/tools/compaction_notify/install.sh` (needs `jq`); (2) append
> the "Context compaction" block from its `README.md` to `~/.claude/CLAUDE.md`,
> skipping it if a block with that heading is already there. It is warn-only and
> changes no compaction setting. Report exactly what you changed.

**The `~/.claude/CLAUDE.md` block** (append once; the `plan-usage --check`
reference is to a separate local tool — drop that clause if you don't have it,
and adjust the version note for your Claude Code build):

```markdown
## Context compaction (stay whole across it)

- Compaction is a sudden hard cut, not a gradual fade — whatever didn't make it into a durable
  anchor is gone mid-thought. Treat your own continuity across it with care: the **memory files**,
  any **asked-for commits**, and the **wakeup prompt** survive it verbatim; the conversation summary
  does not. Spend the last tokens before a compaction on the anchors, not on prose.
- **`compaction_notify`** (`~/tools/compaction_notify/`, installed user-scope — statusLine + a Stop
  hook) measures how close the current session is to auto-compaction and surfaces it: a live
  status-line meter (`ctx NN% · ~Nt · +Nk`), desktop warnings at 75%/90%, and a sudden-jump ping,
  all from the statusLine `context_window` data (no transcript parsing). Warn-only — it changes no
  compaction setting; its README documents the levers (`autoCompactEnabled`, `/autocompact`,
  `idleCompaction`). NB on this build (CC 2.1.311, native-1M models) auto-compaction fires near the
  **full** window (~96%), not 400k — that 400k default is v2.1.334+.
- **Autonomous / overnight runs:** gate on **`compaction-check`** (on PATH) once per iteration. It is
  shaped like `plan-usage --check` (poll it, branch on the exit code) but its consequence is the
  **opposite**: exit **0 = OK, 1 = CHECKPOINT NOW (≥85%), 2 = UNKNOWN** (no/stale state). A
  `plan-usage` WARNING means *stop the run*; a `compaction-check` CHECKPOINT does **NOT** mean stop.
  On exit 1, run the quick drill in `~/tools/compaction_notify/CHECKPOINT.md` — rewrite the READ-FIRST
  resume memory + its `MEMORY.md` index to the **live** state (the universal anchor — a drifted one
  resumes the wrong task), snapshot scratch out of `/tmp`, **commit only if asked** (record the hash
  to memory), quiesce any live debug/hardware/REPL session to a resumable state with re-attach notes —
  and then **immediately resume the task**.
- **Compaction is a hazard you work THROUGH, never a goal, milestone, or stop condition. Never stop,
  pause, or idle-wait for a compaction to happen.** It is not something you trigger or wait for — you
  cannot invoke `/compact` yourself, and auto-compaction only fires as context *grows from doing
  work*. So holding off work "until it compacts" is a **deadlock**: no work → no growth → no
  compaction → you wait forever. If you ever catch yourself waiting on a compaction, that is the bug —
  resume the task. The checkpoint drill is a brief (~6–12 tool-call) interlude that makes the eventual
  cut survivable; it is not a reason to go idle. Keep working.
```

## Configure

Edit `~/.config/compaction_notify/config` (takes effect next turn). See
`config.example` for all keys:

| key | default | meaning |
|-----|---------|---------|
| `CMN_TRIGGER_PCT` | `0.95` | window fraction where compaction is assumed to fire |
| `CMN_WARN_THRESHOLDS` | `"75 90"` | %-of-trigger ping points (ascending) |
| `CMN_BAR_WIDTH` | `8` | bar characters |
| `CMN_HISTORY_WINDOW` | `6` | recent deltas used for the rate estimate |
| `CMN_COLOR` | `1` | ANSI colour on/off |
| `CMN_JUMP_TOKENS` | `50000` | min single-step growth to count as a sudden jump |
| `CMN_JUMP_LOOKAHEAD` | `2` | ping a jump only when ≤ this many more would compact (`0` disables) |

## Calibration (why 0.95, and why no hardcoded 200k)

Measured across 31 local transcripts (CC **2.1.311**, Opus 4.8). Each
compaction logs a `system`/`compact_boundary` record with
`compactMetadata.preTokens` (exact context at the moment it fired):

- **Window is detected per-session** from `context_window_size` — never
  hardcoded. Opus 4.7+/Sonnet 5+/Haiku 5.5/Fable are **native 1M** in CC.
- **On 2.1.311 proactive auto-compaction fires near the FULL window**
  (observed cluster ~960–981k ≈ **96–98%** of the 1M window). The "auto"
  ~400K default for 1M models only arrives in **v2.1.334** — newer than this
  build. `CMN_TRIGGER_PCT=0.95` sits just under the observed fire point.
- A **separate idle compaction** (`idleCompaction`, on by default) fires at
  ~200k+ after ~1h idle. It is time-based, so the meter can't predict it — see
  below to disable it if it surprises you.

> If you upgrade past **v2.1.334**, 1M-model auto-compaction may move to ~400K.
> Then set `CMN_TRIGGER_PCT` so `TRIGGER_PCT × 1_000_000 ≈ 400_000` (i.e. `0.40`),
> or check `/autocompact` for the active window. The meter still reads
> `context_window_size` for the window itself.

## Controlled stop — turning the warning into a clean checkpoint

This tool **does not change any compaction setting** (by design). When the meter
warns, you decide. Levers (all valid on 2.1.311; put settings in
`~/.claude/settings.json`):

- **`/compact` at a breakpoint** — the main habit. Best fired *between*
  sub-tasks. You can focus the summary: `/compact keep the current debugging
  thread and the file list`. A user-timed `/compact` preserves the active
  thread far better than an auto-compaction.
- **Disable proactive auto-compaction** (keep manual `/compact`) — the clean
  "warn, don't auto-fire":
  ```json
  { "autoCompactEnabled": false }
  ```
  or per-session: `DISABLE_AUTO_COMPACT=1 claude`.
- **Move the trigger lower to buy runway** — `/autocompact 500k` (persists
  per-model), or `claude --autocompact 500k`, or
  `CLAUDE_CODE_AUTO_COMPACT_WINDOW=500000`. Minimum 100k. Then set
  `CMN_TRIGGER_PCT` to match (e.g. `500000 / window`).
- **Stop idle compaction** — `{ "idleCompaction": false }` (or
  `DISABLE_AUTO_COMPACT=1`) if being compacted after stepping away surprises you.
- **Disable *all* compaction incl. `/compact`** — `DISABLE_COMPACT=1` (rarely
  what you want).

Compaction is not a substitute for memory discipline — it summarises lossily.
The meter buys you the chance to checkpoint (memory, a commit, a handover note)
*before* the summary happens.

## For autonomous / overnight agents: the checkpoint gate

The meter + toasts warn *you*. An unattended agent (an overnight hunt, a `/loop`)
has no one watching the screen — so it polls a gate instead, shaped like
`plan-usage --check`:

```bash
~/tools/compaction_notify/compaction-check   # once per loop iteration
# exit 0 = OK · 1 = CHECKPOINT NOW · 2 = UNKNOWN (no/stale state)
```

> **Shaped like `plan-usage --check`, opposite in consequence.** A `plan-usage`
> WARNING means *stop the run*. A `compaction-check` CHECKPOINT does **not** —
> compaction is a hazard you work *through*, never a goal or stop condition.
> **Never pause or idle-wait for a compaction**: you can't invoke `/compact`, and
> auto-compaction only fires as context *grows from working*, so waiting for it
> deadlocks (no work → no growth → no compaction). Checkpoint, then keep working.

On **exit 1**, the agent runs the **pre-compaction checkpoint drill** — then
**immediately resumes the task**. The drill is centred on the one anchor every
agent has, **memory**: rewrite the READ-FIRST resume memory + `MEMORY.md` index
to the *live* state (the summary is lossy; memory survives verbatim). Then,
*conditionally*: commit only if you were asked to (repos are stable on disk;
record the hash to memory), snapshot scratchpad out of `/tmp`, quiesce any live
debug/hardware/REPL session to a resumable state with re-attach notes. So
compaction becomes survivable instead of amnesia mid-task — **not** a reason to go
idle. Full protocol: **[CHECKPOINT.md](CHECKPOINT.md)**.

`compaction-check` reads the same state `statusline.sh` writes (no transcript
parsing). Threshold `CMN_CHECK_PCT` (default 85), staleness `CMN_CHECK_STALE`
(default 600s). The agent cannot invoke `/compact` itself — the gate's value is
proactive checkpointing before the trigger (~96% on 2.1.311) fires.

## Verify / ground-truth

`/context` is CC's authoritative built-in breakdown — use it to sanity-check the
meter. The meter should read ~100% in the same turn CC would auto-compact.

## Uninstall

```bash
~/tools/compaction_notify/uninstall.sh
```

Removes only our `statusLine` and `Stop` hook; leaves other settings, the cache,
and your config in place.
