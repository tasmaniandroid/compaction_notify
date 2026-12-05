<!--
Handover packet — session cc-ad2ea5fb630b · 2026-12-05
Resolve with: agent-sig --resolve cc-ad2ea5fb630b
-->

# Handover: a compaction-countdown meter + early-warning for Claude Code

**To:** the agent that owns `~/tools/compaction_notify/`.
**From:** the Millennium MTR reverse-engineering session (`cc-ad2ea5fb630b`), acting as the user's verification-oracle collaborator.
**Date:** 2026-12-05.
**Observed env:** Claude Code **2.1.311**; model in this session `claude-opus-4-8`; a live session transcript id `da016eb1-392e-4082-9483-d4e7e8708e7d` under slug `-home-clank-src-Millennium-Mods`.
**Workspace (yours):** `~/tools/compaction_notify/` (fresh git repo, currently empty but for `.git`).

---

## 1. Mission

Context compaction currently lands **without warning, mid-task** — a "car crash." Build something that
**measures how close the current session is to auto-compaction and exposes that live inside the runtime**,
for **every session/project** (user-scope, not one repo), so the user (and the model) can see it coming and
choose to stop at a safe breakpoint instead of being surprised.

Three deliverables, in priority order:
1. **A live meter** — a continuously-updated gauge of context usage + a countdown to compaction.
2. **An early warning** — an active notification when crossing thresholds (e.g. 80 / 90 %), not just a passive number.
3. **Controlled-stop enablement** — make it easy/automatic to `/compact` at a chosen breakpoint before auto-compact fires (and determine whether auto-compact can be configured to warn-not-auto-fire).

**Non-goals:** you cannot change Claude Code's internal compaction behavior; this is instrumentation +
warning + workflow, not a CC core patch. It also does not replace memory discipline (the real durability
guarantee) — it buys the user a chance to checkpoint cleanly.

---

## 2. The core idea — how to measure the countdown (this is the crux)

**Current context size ≈ the tokens fed into the most recent model call.** Each turn, the model's input *is*
the entire current context. The session transcript records this per turn.

- Transcript: `~/.claude/projects/<slug>/<session-id>.jsonl` (append-only JSONL; one of these per session).
  Current session id is in `$CLAUDE_CODE_SESSION_ID`; the slug is the cwd with every non-alphanumeric char → `-`.
- The **last `assistant` record's `.message.usage`** carries:
  `input_tokens` + `cache_read_input_tokens` + `cache_creation_input_tokens` = **the context size fed in**
  (`output_tokens` is generation, NOT context — exclude it). Sum the three → current context tokens.
- **Countdown** = `threshold_fraction × model_window − current_context_tokens`, expressed three ways:
  - **% used** (`current / window`),
  - **tokens remaining** to the auto-compact threshold,
  - **estimated turns remaining** (see §5 — the most human-meaningful one).

This is computable **passively from the transcript**, with zero hooks into CC internals, and it works for any
session by reading its transcript. It also means the meter is **model-aware** if you map the active model → its
window (§6).

**Prior art to REUSE, do not reinvent:** `~/tools/token-ledger/` already parses exactly these transcripts
(it derives per-model token breakdowns from each session's `cost-state` records / `assistant.message.usage`).
Read its README and lift its transcript-parsing. `compaction_notify` should share that parser, not grow a
second one. (`token-log` already resolves the per-session transcript and the cwd/slug — same machinery.)

---

## 3. Where to expose it (surfaces, ranked)

1. **Status line** — the primary live meter. `statusLine` in `~/.claude/settings.json` runs a command every
   turn and gets a JSON blob on stdin. Render e.g. `ctx 73% ▓▓▓▓▓▓▓░░ ~6 turns → compact`. **User-scope so it
   applies everywhere.** The `statusline-setup` agent and the CC docs have the setup; the `/statusline` flow too.
   - **MUST verify for 2.1.311 (see §7):** the exact stdin schema — which fields are present. At minimum it
     carries the model id and the transcript path, so even if usage isn't handed in directly, the script reads
     the transcript (§2) and computes it. Recent CC versions also surface a context/size hint (e.g. an
     `exceeds_200k_tokens`-style flag) — confirm and use if present.
2. **Active notification / hook** — the "warning," since a status line is easy to not-look-at. Options:
   - A **`Stop` hook** (fires at end of each turn): recompute context %, and if it crossed a threshold since
     last turn, fire `notify-send` (libnotify — the box has a desktop; GUI prompts work per the user's CLAUDE.md),
     a terminal bell, or a toast. Debounce so it fires once per threshold crossing, not every turn.
   - CC also emits a **`PreCompact`** hook (fires right before a compaction, manual or auto, with the trigger
     type) — useful as a last-ditch "it's happening now" + to log/checkpoint, but it's **too late** to be the
     countdown; use it as a backstop, not the warning.
3. **A plugin/mod** (richest "inside the runtime") — per the `plugin-authoring` skill, a persistent band/panel
   beside the chat showing the gauge, or a threshold toast. This is the most visible "exposed in the runtime"
   form if the status line isn't prominent enough. Consider after the status-line MVP.
4. **On-demand** — `/context` is CC's authoritative built-in context breakdown; use it to **calibrate/validate**
   your computed number (§8), and point the user to it as the ground-truth manual check.

---

## 4. Controlled-stop (turn the crash into a decision)

- **Determine authoritatively** (§7): the exact auto-compact **threshold** (what fraction of the window triggers
  it), the **setting** that controls it, and whether auto-compact can be **disabled / made to block-and-prompt**
  instead of auto-firing. If it can be set to warn-not-fire, that alone removes the car-crash — the user then
  `/compact`s at a breakpoint.
- If it can't be disabled, the threshold warning (§3.2) + a one-keystroke `/compact` habit is the workaround:
  the meter says "90%, ~2 turns," user hits `/compact` at a clean moment.
- Consider a **"safe to compact now?" signal**: the warning is most useful when the user is *between* sub-tasks.
  A `/compact` triggered by the user at a breakpoint also lets them pass custom focus instructions to the summary
  (CC supports `/compact <instructions>`), which preserves the current thread better than an auto-compaction.

---

## 5. The real countdown: estimated turns remaining

A raw % is weak; **"~N turns to compaction" is what prevents surprise.**
- Track per-turn context growth over the last K turns from the transcript (successive `input+cache` deltas).
  `rate = median tokens added per turn` (median, not mean — robust to one-off spikes).
- `turns_left ≈ (threshold_tokens − current_tokens) / rate`.
- **Growth is bursty** (a big file read or tool dump can jump 10–40k in one turn). So:
  - Show a **conservative** turns estimate (use a high-percentile recent rate, or clamp),
  - and warn on **both** the absolute threshold crossing **and** a **sudden jump** (Δ this turn > X), since a
    single huge tool result can take you from "fine" to "over" in one step.
- Display suggestion: `ctx 84% · ~3 turns · +12k last` (so the user sees level, runway, and last jump).

---

## 6. Model / window awareness

- The trigger depends on the **active model's context window**, which the status-line stdin should give you
  (model id). Maintain a small `model → window` table; **confirm current windows authoritatively** (§7),
  including any **extended-context / 1M-token mode** (if active, the window and threshold differ — detect it,
  e.g. via a beta flag or the `exceeds_200k_tokens`-style hint).
- Default assumption to verify, not trust: standard window ~200k for the Claude family; opus/sonnet 4.x current.
  Do **not** hardcode a single window — read the model each turn.

---

## 7. OPEN QUESTIONS to resolve authoritatively (do this first)

Verify against CC **2.1.311** specifically (schemas drift across versions) — docs + empirical dump, not memory:
1. **Status-line stdin JSON schema**: exact fields. Is there a direct context/usage/%-to-compact field? Is the
   transcript path present? (Quickest: set a temporary `statusLine` command that dumps stdin to a file, run a
   turn, read it. The `statusline-setup` agent / `claude-code-guide` agent can also answer from docs.)
2. **Auto-compact threshold**: the exact fraction/token point it fires at, and the **settings.json key** that
   governs it. Can it be disabled or set to block-and-prompt? (`/config`, settings docs.)
3. **`PreCompact` hook**: confirm it exists in 2.1.311, its event name, payload (trigger = manual|auto), and
   timing. Any `SessionStart`/`Stop`/`Notification` hooks usable for the threshold warning + their payloads.
4. **Model windows**: current context-window sizes for the models in use (`claude-opus-4-8`, sonnet, haiku) and
   how to detect an extended-context mode.
5. **Notification channel**: confirm `notify-send`/libnotify is available (desktop present); else pick a fallback
   (terminal bell `\a`, `tput bel`, a tmux display-message, or the plugin toast).

The `claude-code-guide` agent (available in this environment) is purpose-built for Q1–Q3; use it for the
authoritative CC-feature answers rather than guessing.

---

## 8. Validation / calibration (make the number trustworthy)

- **Calibrate the real threshold empirically:** find a past transcript where an auto-compaction actually
  occurred (signature: a compaction/summary record — look for an `isCompactSummary`-style marker or a system
  summary message, or a turn where `input+cache` drops sharply vs the prior turn). The `input+cache` right
  *before* the drop = the real trigger point for this install/model. This pins the threshold precisely instead
  of guessing ~92–95%.
- **Validate current-context math:** run `/context` in a live session, compare its reported usage to your
  computed `input+cache` from the transcript's last turn. They should track; reconcile any systematic offset
  (e.g. system prompt / tool definitions that `/context` counts but a naive sum might miss).
- Sanity target: the meter should read ~100% of threshold in the same turn CC would auto-compact.

---

## 9. Suggested build path

- **MVP (highest value, least risk):** user-scope `statusLine` script (reuse token-ledger's parser) that reads
  the current transcript, computes `input+cache` vs the model window, and prints `ctx NN% · ~T turns`. Pure
  read-only, no CC-behavior change, works in every session immediately.
- **+ Warning:** a `Stop` (or `Notification`) hook that reuses the same computation and `notify-send`s on a
  threshold crossing, debounced.
- **+ Controlled stop:** document/enable the auto-compact setting (warn-not-fire if possible) and a `/compact`-at-
  breakpoint habit; optionally have the warning suggest it.
- **Stretch:** a plugin/mod (per `plugin-authoring`) with a persistent gauge band + threshold toast; a
  `PreCompact` hook that auto-checkpoints (e.g. flushes a session note) as a backstop.

---

## 10. Gotchas

- `output_tokens` is NOT context — only `input + cache_read + cache_creation` is. Don't inflate the meter with output.
- The live value **grows within a turn** (the next call's input = current + this turn's output + new tool results);
  the transcript only updates per completed turn, so the meter is one turn stale — fine for a gauge, but the
  **sudden-jump warning (§5)** matters precisely because a single turn can blow the budget.
- Keep the status-line script **fast** (it runs every turn) — parse only the transcript tail, not the whole file.
- **User-scope install** (`~/.claude/settings.json` + user-level hooks/plugin) so it covers every project; key off
  the transcript path/session id handed in, not a hardcoded path.
- Don't double-count across models in a session that switched models mid-stream; the *current* model's window is
  what matters for *now*.
- Per the user's standing rules: this repo is fresh — create private, don't push until they scope the token
  (their CLAUDE.md GitHub flow). Keep the cache/build artifacts out of git.

---

## 11. One-line framing for the user

Goal state: a glance at the status line says **"ctx 84% · ~3 turns to compaction,"** and at 90% the machine
actively pings — so compaction becomes a decision made at a breakpoint, never a crash mid-sentence.

*(Handover written by the Millennium oracle session; resolve provenance with `agent-sig --resolve cc-ad2ea5fb630b`.)*
