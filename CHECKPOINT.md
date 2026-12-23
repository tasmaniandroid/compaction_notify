# Pre-compaction checkpoint protocol (for autonomous / overnight agents)

Compaction replaces the live conversation with a **lossy summary** — a *faint
whisper* of what you knew. It can't be stopped from inside the run. The goal of
this drill is simple:

> **Make the durable anchors complete and current enough that a restored instance
> resumes with zero rediscovery — so the summary becomes a bonus, not a
> dependency.** The user's framing: *"I want you, not a faint whisper of you, to
> pop back."*

Distilled from a real long autonomous session (handover
`handovers/2026-12-05_pre-compaction-routine_softools-0c.md`).

## Lossy vs durable — spend your last tokens on the durable

What the summary blurs is lost. What survives a compaction **verbatim**:

| Anchor | Survives? | Who has it |
|---|---|---|
| **Memory files** (`~/.claude/projects/<slug>/memory/*.md` + `MEMORY.md`) | ✅ reloaded every future session | **every agent** — the universal anchor |
| **Git commits** (code + committed artifacts) | ✅ on disk, immune to summary | only if you're in a repo you can commit |
| **Scheduled-wakeup `prompt`** (autonomous `/loop` / ScheduleWakeup) | ✅ re-invocation carries it verbatim | only autonomous loops |
| The conversation / your reasoning | ❌ summarized, lossy | — |

So reorder the last tokens toward anchors, not prose.

## The gate

Poll once per loop iteration, like `plan-usage --check`:

```bash
compaction-check            # 0 = OK · 1 = CHECKPOINT NOW · 2 = UNKNOWN (no/stale state)
```

On **exit 1**, run the drill below while you still have runway (it's ~6–12 tool
calls; that's why the gate trips at 85%, not 95% — don't leave it so late a
single big read compacts you mid-drill), **then immediately resume the task**.
**Exit 2** (UNKNOWN) is not a stop on its own — note it and continue.

> ⚠️ **Shaped like `plan-usage --check`, but the opposite in consequence.** A
> `plan-usage` WARNING means *stop the run*. A `compaction-check` CHECKPOINT does
> **not** mean stop — compaction is a hazard you work *through*, not a goal or a
> stop condition. **Never pause, go idle, or "wait for the compaction to
> happen."** You cannot invoke `/compact`, and auto-compaction only fires as
> context *grows from doing work* — so waiting for it is a deadlock (no work → no
> growth → no compaction → you wait forever). Checkpoint, then keep working.

## The drill

**1 and 2 are the universal core — do them even if you can do nothing else.**

1. **Rewrite your READ-FIRST memory to the CURRENT state.** Keep one memory
   flagged *"READ THIS FIRST after a compaction"* (e.g. `active-work-resume`).
   Rewrite it to the **live** task, workspace, harness, status, next action,
   boundaries, peer, key handles. The #1 failure mode observed: this memory had
   drifted to a *previous phase's* history (414 lines) and would have sent the
   restored instance to resume the **wrong task**. Explicitly label any other
   memories that are now *mothballed* context so they aren't mistaken for live.
2. **Fix the `MEMORY.md` index pointer** so its one-line entry matches the
   rewrite (it's scanned first; a stale pointer undoes step 1).
3. **Capture ranked insights + next-levers** — the *conclusions* a restored
   instance would otherwise re-derive, not just state. ("The 19 failures are
   harness bugs not reconstruction gaps: (a)… (b)… — fix these first, high
   payoff." One line saves an hour.)
4. **Commit only if you were told to commit at compaction.** The repositories
   are reasonably stable on disk, so a commit isn't always needed. If you were:
   commit following all the normal guidelines for that repository; consider
   making a **temporary local branch** and documenting it. Remember you can
   always **roll back** that commit if it turns out it wasn't needed. **Record
   the commit hash to memory** so that on return you can tell whether you're
   behind or ahead. (Either way, move any analysis worth keeping out of
   `/tmp`/scratchpad into a durable file — `/tmp` can clear between sessions.)
   *Skip the commit if you weren't asked to.*
5. **If you hold a live/stateful connection** — a debugger, JTAG/SWD, serial
   console, an `fm3-tool`/lock, a GhidraMCP session, an open REPL — bring it to a
   safe, documented point and **write down how to re-attach** (target state,
   breakpoints, what you were about to do). After compaction the live handle is
   gone from your memory; the note is your only way back. *Skip if you hold none.*
6. **Autonomous loops:** make the ScheduleWakeup `prompt` re-state the task
   verbatim, so the re-invocation restates the job even if the summary blurs it.
7. **Then get back to work — do not wait for the cut.** With the anchors set
   down, the eventual compaction is survivable, so resume the task immediately.
   If a *user* is present they may `/compact <focus>` at this clean break (an
   agent can't invoke it, and a user-timed compact preserves the thread better
   than an auto one) — but you never stop or idle to make that happen.
   Unattended, auto-compaction fires on its own near the full window (~96% on
   2.1.311) *because you kept working*; steps 1–3 are what make it painless.

## Acceptance test

A restored instance should read `MEMORY.md` → the READ-FIRST memory → one or two
linked design memories → and **pick up the exact next action without re-reading
the codebase or re-deriving decisions**. If it would have to rediscover
something, that something belongs in an anchor *now*.

## A READ-FIRST memory, by shape

Not every run is a firmware rebuild, but the skeleton generalizes — see the
verbatim real example in the handover. Frontmatter `description` carries the live
task in one line; body leads with **READ THIS FIRST after a compaction** and the
live companion memories, then: **Mission · Current workspace · Status (dated) ·
Live task / next action · Boundaries · Peers · Key commits.** Keep it current;
label mothballed memories as such.

## Tuning

`CMN_CHECK_PCT` (default 85) — gate threshold. `CMN_CHECK_STALE` (default 600s) —
when state counts as stale. Set in `~/.config/compaction_notify/config`.
