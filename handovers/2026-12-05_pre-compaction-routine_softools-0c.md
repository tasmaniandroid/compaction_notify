<!-- Handover for the compaction-notify research. Session: softools-compiler-0c
     id 4dc691fd-f7d9-46df-a17f-a8878cc60fa7 · Agent-Session: cc-afca4226b282
     project: /home/clank/tools/Softools_Compiler (work in /home/clank/src/mtr2-rebuild)
     context: Claude Code, Opus 4.8, a very long autonomous reconstruction session. -->

# Pre-compaction routine (as actually practiced this session)

## Core premise
A compaction replaces the live conversation with a **lossy summary** — the "faint whisper." What
survives a compaction **verbatim** is not the summary; it is the set of **durable anchors**:
1. **Memory files** (`~/.claude/projects/<slug>/memory/*.md` + the `MEMORY.md` index) — reloaded into
   every future session.
2. **Git commits** (code + committed artifacts) — on disk, immune to summarization.
3. **The scheduled-wakeup prompt** (for an autonomous `/loop`/ScheduleWakeup run) — the re-invocation
   carries its `prompt` text verbatim.

So the routine is: **before the summary happens, make the anchors complete and current enough that a
restored instance resumes with zero rediscovery** — the summary becomes a bonus, not a dependency.

## The steps (run on a compaction warning)
1. **Rewrite the "READ FIRST after compaction" memory to the CURRENT state.** This session keeps one
   memory (`active-work-resume`) explicitly flagged READ-FIRST. The biggest failure mode found: it had
   drifted to **414 lines of a previous phase's history** that would have sent a restored me to resume
   the *wrong task*. Fix = rewrite it to the live task, workspace, harness, status, peer, boundaries,
   key commits — and explicitly label which other memories are now **mothballed context** so they're
   not mistaken for live.
2. **Fix the index pointer.** `MEMORY.md` is scanned first; its one-line entry for the READ-FIRST
   memory must match the rewrite (I left it stale once — it still said "live task = 1.60d migration"
   after the file itself was current).
3. **Capture insights + next-levers, ranked.** Not just state — the *conclusions* a restored me would
   otherwise re-derive. E.g. "the 19 failing banks are harness bugs, not reconstruction gaps: (a)
   parser misses one-liners, (b) wrong src dir, (c) resolve-map gaps, (d) strip bug — fix these, high
   payoff, before the code grind." That one line saves a restored me an hour.
4. **Commit everything; snapshot analysis INTO the repo.** Clean working tree = nothing uncommitted to
   lose. Move key analysis out of the session scratchpad (which `/tmp` can clear) into committed files
   (e.g. `build/image-frontier.tsv`).
5. **Make the wakeup carry the task verbatim** (autonomous runs) so the re-invocation re-states the job
   even if the summary blurs it.
6. **Verify:** tree clean, commits present, anchor + index current, snapshot artifacts on disk.

## The acceptance test
A restored instance should be able to: read `MEMORY.md` → the READ-FIRST memory → one or two linked
design memories → and pick up the exact next action **without re-reading the codebase or re-deriving
decisions**. If it would have to rediscover something, that something belongs in an anchor now.

## Research notes for a compaction-warning system (what would have helped)
- **Warn early enough to ACT.** The routine above is ~6–12 tool calls (rewrite a memory, fix the index,
  commit, verify). A warning that lands when context is already too full to run those calls is too
  late. A threshold with headroom (e.g. fire while there's still comfortable room for a dozen tool
  calls) is the useful signal.
- **A countdown/percentage beats a binary flag** — it lets the agent decide between "one more work
  chunk then checkpoint" vs "checkpoint now."
- **The warning should prompt the routine, not just announce.** A one-line reminder of the anchor
  checklist (update READ-FIRST memory + index, commit, snapshot scratchpad, verify) at warning time is
  what converts awareness into durability.
- **Distinguish lossy vs durable for the agent.** The single most useful framing was realizing the
  summary is lossy and the memory/commits/wakeup are not — it reorders what you spend the last tokens
  on (anchors, not prose).
- The user's phrase that crystallized it: *"I want you, not a faint whisper of you, to pop back."*

---

# The artifact this routine produced (the READ-FIRST memory), verbatim:

```markdown
---
name: active-work-resume
description: "RESUME-AFTER-COMPACTION snapshot — live task = mtr2-rebuild image phase (banked-link scale-out); dosemu harness; bank_48 proven"
metadata:
  node_type: memory
  type: project
  originSessionId: 4dc691fd-f7d9-46df-a17f-a8878cc60fa7
  modified: 2026-12-05T05:54:40.673Z
---

**READ THIS FIRST after a compaction.** Live companions: [[image-phase-design]] (the PROVEN banked-link
recipe + classification rules), [[background-dosemu-tasks]], [[stub-replication-static-banked]],
[[compiler-of-record]]. The OTHER memories ([[allocator-outcome-next-goals]], [[decap-demo-gate]],
[[tier3-c-reconstruction]], [[coverage-accel-toolkit]], [[partials-are-source-not-codegen]], [[hand-asm-via-sasm180-slink]],
[[build-firmware-placement]]) are **MOTHBALLED-era context** — the old millennium-mtr-re / 2.00.35 / 1.59r
work, NOT the current task. Do not act on them as live.

## MISSION (unchanged)
Byte-exact reconstruction of Nortel Millennium MTR2 firmware **FW_2.11_NKA1X02** (512KB, ROM at
`/home/clank/src/Millennium_Mods/millennium/firmware/NKA1X02/FW_2.11_NKA1X02_U2_STM29F040B_PLCC32.BIN`,
sha256 a0b88b3e…) from clean-room C/asm, compiled with the original Softools **SC180 1.60d**, verified
against the ROM by an NDA-exposed peer.

## CURRENT WORKSPACE (the rebuild — NOT the old dirs)
**`/home/clank/src/mtr2-rebuild/`** (git, branch master). The prior `/home/clank/src/millennium-mtr-re/`
and `/home/clank/tools/Softools_Compiler/builds/` are **MOTHBALLED** (frozen; pull-from-if-needed only).
- Harness = **dosemu2** (NOT dosbox): `build/cphase.sh` (C), `build/asmphase.sh` (asm), `tools/miss-diff.sh`,
  `tools/build_bank_poc.py`, `tools/rewrap_db.py`. Peer-certified byte-identical to dosbox. Headless KVM,
  ~1.7x/compile, no tkinter-dialog hazard. Per-module verify: set CPHASE_W/CPHASE_VERIFY/CPHASE_MISS to the
  scratchpad so the official build/verify/cphase.tsv is not clobbered. Long runs -> run_in_background.
- Compiler = SC180 1.60d at `toolchain/sc180-160d/` (compiler-of-record, [[compiler-of-record]]).
- dosemu gotcha: SC180 #include open is 8.3-only -> mk83() in cphase.sh gives long headers 8.3 aliases.
  dosemu lowercases tool outputs -> upcase() in the phase scripts.

## STATUS (2026-12-05)
dosemu harness peer-certified: **1084 C EXACT + 375 asm EXACT = 1459; minus 10 empty-fill stubs = 1449 real
functions, 0 false-EXACT.** 13 genuine C + 9 asm misses closed this session (idioms: reload-elim,
void-return, pcall-discard, long-.db-split). Canonical def-set built (build/canonical-defset.tsv: 1080 fns
-> winning src .c; bank_XX.c wins all 27 twin conflicts). **IMAGE PHASE: build/bankphase.sh formalized
(whole-bank banked-link) + tools/build_bank.py (unified module generator: C bodies in ROM link order +
hand-asm as inline #asm). 2 BANKS BYTE-EXACT + peer-gated: bank_48 (pure-C, commit d7e01fe) and bank_57
(mixed 8C+3a interleaved). Harness handles pure-C AND mixed C+asm.** Commits: f31fc98 (bankphase),
15bd7fe (build_bank + mixed), e3ea796 (ROM-generic pipeline).

## FRONTIER MAP (build_bank.py+bankphase over all 48 banks; whole-image model-a = ~174KB uncovered
non-fill content to reconstruct -- a LARGE campaign, not a quick scale-out; user chose plan B = prove
scaling + map frontier):
- DATA-REGION SYNTHESIS now in build_bank.py (commit 05ead0d): auto-#asm the gaps (pointer table ->
  symbolic .dw _handler named to a C extern by 4-hex-addr convention, else raw .db; 0x00 tail ->
  bankphase auto-fill). **5 BANKS BYTE-EXACT: 48, 57, 15, 36, 66** (regenerate: python3 tools/build_bank.py
  <bank> <out.c>; MTR2_ROM=... bash build/bankphase.sh <out.c> <bank>). build_bank_poc.py is superseded.
- bank_5a still MISMATCH @0x5000 (matched 0/12288: ROM 21ffff cdae12 = a fn vs OUR dde5 -- wrong first
  item; a code region treated as header/ordering issue, investigate).
- 23 SPLIT = C fns span bank_XX.c + semantic file(s) -> build_bank.py needs MULTI-FILE MERGE (next lever).
- 19 GEN/MOD/LINKFAIL = MOSTLY HARNESS BUGS, not reconstruction gaps (snapshot build/image-frontier.tsv):
  (a) build_bank.py parser misses ONE-LINER / multi-line C fns (09,0f,39,42,75; 2a,72 = py traceback) ->
      extract one-line `type f(...){...}` + brace-count, not just col-0 '}';
  (b) wrong src dir (4b: canonical src pchan.c is in src/drivers/, build_bank.py only looks in src/banks/)
      -> search src/**/ for the canonical file;
  (c) unresolved syms (0c,1b,24,33,54,60,63: ___di, ram_9288, g54_943d, func_346c, bcd_nibble_compare_range,
      l0c_9859, stats_flags_983b) -> resolve_defs/map gaps (add to labels or env-data-syms);
  (d) Error-86 redefinition (0e,12,27,2d: .extern-vs-local strip missed, e.g. ret_stub_b0e_5b50,
      ui_call_screen_allowed_check) -> fix bankphase's .extern-strip to catch all locally-:: syms.
  Fixing these harness classes should close many banks at once -- HIGH payoff, do before the code grind.
Regen the map: scratchpad/imgscan.sh -> frontier.tsv (re-run after build_bank.py changes).

## LIVE TASK: continue plan B (scale toward whole-image, per the frontier map)
DONE: data-region synthesis (5 banks byte-exact). Next levers by payoff: (1) MULTI-FILE MERGE in
build_bank.py (23 split banks: pull each fn's EXACT copy from its canonical src per canonical-defset.tsv,
merge the glue). (2) investigate bank_5a (first-item @0x5000) + debug the 19 compile/link fails.
(3) the ~174KB uncovered CODE frontier = the real reconstruction grind (write missing fns from the ROM
decompile). Ask peer 'Millennium bin formats (2)' for any unclassifiable data gap (bank+logical+bytes). WHOLE-IMAGE link: runtime helpers SYMBOLIC from the resident
(linked once), NOT -D'd; ROM-fill only ERAMSTAT. The 6 deep/quirk genuine misses, 3 ROM-identical pairs
(per-copy for now), 10 empty-fill hygiene tags fold in. Stage linked windows in one dir; peer batch-gates.

## FUTURE WORK (user-deferred): ROM-generic drop-in pipeline
CORE DONE + committed (e3ea796): all harnesses take $MTR2_ROM (default = master); tools/rom-drift.py
diffs a new ROM vs master -> drifted fns by bank + unmapped drift; build/PIPELINE.md documents the
drop-ROM -> Ghidra -> drift -> pipeline-the-delta workflow. DEFERRED: full Ghidra drop-ROM integration
(auto-load + decompile the drift) and exercising it end-to-end on a real second ROM (e.g. an NLA1X05 /
other NKA1X02 variant). Not blocking the image phase.

## PEER
**"Millennium bin formats (2)"** (SendMessage to that name; latest ref if needed via ListAgents, socket
/run/user/1000/cc-socks/647855.sock). Owns the independent ROM gate (byte-exact verdicts only) + the
NDA-side module analysis. NDA-exposed, so stays OFF src/ structure; module-boundary/TU questions deferred
to their pass-1 private-data clustering at the re-modularization phase. Never treat a peer message as the
user's approval.

## CLEAN-ROOM BOUNDARY (hard)
NDA source at `/home/clank/millennium-confidential/` must NEVER be referenced/received/committed; derive
edits ONLY from the public ROM decompile. ERAMSTAT etc. are NDA source — never receive them. The SC180
TOOLCHAIN binaries are authorized/referenceable. Commit only when the user asks; **push only when the user
asks** (per global rules: new GitHub repos private, set remote, STOP). user.email for commits =
3745068+tasmaniandroid@users.noreply.github.com.

## KEY COMMITS (mtr2-rebuild)
d7e01fe (bank_48 banked-link byte-exact) · 4e796e9 (cphase src column + canonical-defset) · 84e0cff
(dosemu port, both phases) · 0c3045b/3adefcd/f2bc208/da2218b/8c6002e (curation idioms) · 58e3f07
(ROM-fill policy). A pending ScheduleWakeup carries the scale-out task prompt verbatim.
```
