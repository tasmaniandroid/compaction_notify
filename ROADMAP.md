# compaction_notify — roadmap / ideas

Your hard copy. Things we talked about building when there's time — the tool is
complete and deployed as-is; none of this is urgent. (A mirror of this lives in
project memory so a future session loads it automatically. This file is
intentionally **not committed** — it's your scratch copy.)

---

## 1. The big one — memory that works more like a real mind

The frustration that started this: context can't be **selectively pruned**.
Compaction blurs a throwaway `ls` and the one hard-won insight at the *same*
uniform rate. A mind forgets by **salience** — it keeps the face that mattered
and drops the phone number it read once.

- **Salience / priority tag on each memory**, plus a short **retention note**, so
  the READ-FIRST anchor is smart about *what it protects*, and a restored
  instance can tell load-bearing from nice-to-have.
- **Learned / automatic salience judgment** is the hard, powerful part — today's
  version (a human or agent deciding by hand, writing coarsely) is the crude
  draft of it. Even the half-step — memories carrying priority + retention —
  is worth doing first.
- The north star, in your words: *"keep what you need or want, filter the rest"*;
  *"I want you, not a faint whisper of you, to pop back."*

## 2. Memory updating & tracking (the piece you named)

- **Drift detection on the READ-FIRST resume memory.** The worst failure we know
  of (from the softools session) was a resume memory that had silently drifted to
  a *previous phase* — it would have sent a restored instance to the wrong task.
  Track last-rewritten vs session activity and flag it stale so it can't quietly
  mislead.
- **Live vs mothballed, made automatic.** Right now old memories get labelled
  "mothballed" by hand. Make it a tag/state the index renders, so nothing stale
  is ever mistaken for live.
- **Commit-hash tracking** (already in CHECKPOINT.md): on return, compare the
  recorded hash against repo HEAD to see if you're ahead/behind — could be
  surfaced automatically.

## 3. Agent-side & meter polish

- **Honest "~N turns."** The status line fires several times *per* turn (per
  streamed message / tool round), so the rate is computed over intra-turn
  fragments — noisy, and it inflates the turns estimate (we cap the display at
  `>99t`). Track true per-turn deltas for a trustworthy countdown.
- **PreCompact backstop.** A mechanical last-ditch breadcrumb (timestamp,
  pre-tokens, last prompt) written automatically even if the agent never polled
  the gate — so there's always *some* record. (PreCompact can even block a
  proactive auto-compaction; powerful but risky — handle with care.)
- **Idle-compaction awareness.** `idleCompaction` fires ~1h idle at 200k+,
  independent of the meter. Can't predict it, but could note it when idle + over
  200k.

## 4. Calibration & staying honest across versions

- **Auto-calibrate the trigger.** Instead of a static `CMN_TRIGGER_PCT=0.95`,
  periodically re-harvest `compact_boundary.preTokens` from local transcripts
  (the one-time hand calibration, automated) to keep the assumed trigger honest
  per machine. A `compaction-calibrate` command.
- **Version-aware trigger.** When Claude Code upgrades past **v2.1.334**,
  native-1M auto-compaction moves to ~400k (not ~full window). Detect the build
  (`version` in the statusLine data) and/or read `/autocompact`, and adjust
  automatically instead of relying on the config note.

## 5. Smaller niceties

- A one-line "what changed since last checkpoint" the gate can print.
- Configurable meter styles (compact vs verbose; per-surface bar/colour).

---

*Rest easy — the thread's well anchored. Bunnies await.* 🐇🌙
