# DéjàView — Mirror-Aware Display Reading & Restore (fix plan)

> **For agentic workers:** execute with superpowers:subagent-driven-development (Tasks M1–M3 are the code; Task M4 is the human hardware checkpoint). Steps use checkbox (`- [ ]`) tracking. This plan supersedes the original Task 17 as the real hardware checkpoint.

**Status of parent work:** The main plan (`2026-06-29-dejaview.md`) is fully implemented on branch `feat/dejaview-implementation` (17/18 tasks + final review + fixes; 51 tests green). This fix plan addresses a bug discovered during the pre-Task-17 hardware experiment.

---

## Motivation — a reproduced, evidence-backed failure

**The bug:** `QuartzDisplayReader` and `QuartzDisplayApplier` enumerate displays with `CGGetActiveDisplayList`, which returns only *active/drawable* displays. A **hardware-mirrored** secondary display is *online but not active* (it shares its master's framebuffer), so `CGGetActiveDisplayList` **silently omits it**. DéjàView therefore cannot see, capture, or restore any mirror relationship — making the entire mirror feature in the domain model (`DisplayState.mirrorOf`, `PlanBuilder`'s `setMirror`/`unsetMirror`) dead on arrival.

**The hardware rig (Robert's):** MacBook Pro (built-in Retina) + **two identical ViewSonic VX2476-SMHD-2 externals**, EDID serials **YCB261701158** ("…158") and **YCB261701165** ("…165"). Normal layout: one external hardware-mirrors the built-in, the other extends.

**Reproduced failure (2026-07-01, four dock replug cycles):**

| cycle | extended panel | extended `DisplayUUID` (what `dejaview status` shows) | outcome |
|---|---|---|---|
| 1 | serial …165 | `D8629C5E-917D-841E-0401-C00E0ECD20D7` | correct |
| 2 | serial …165 | `D8629C5E-917D-841E-0401-C00E0ECD20D7` | correct |
| 3 | serial …158 | `AFB0F297-2EC6-E701-FF65-BA5502CEF699` | **role swap** |
| 4 | serial …165 | `D8629C5E-917D-841E-0401-C00E0ECD20D7` | correct |

**Findings:**
1. On some replugs the two identical monitors **swap mirror/extend roles** (non-deterministic dock port enumeration). macOS's native arrangement memory does not reliably re-pin roles to specific physical panels. This is the failure Robert originally hit.
2. **`DisplayUUID` is stable per physical panel** (D8629C5E ↔ …165 in 3/3 cycles; AFB0F297 ↔ …158). Identity is anchored to the EDID serial and never drifted. DéjàView's UUID-pinning premise is **validated** — it is the correct fix for this failure.
3. **But** `dejaview status` only ever shows the built-in + the *extended* panel (the mirrored one is invisible). So DéjàView currently cannot represent the full 3-display arrangement, cannot detect the swap, and cannot correct it.

**Goal:** DéjàView sees, captures, and restores **all online displays including hardware-mirrored ones**, so a UUID-pinned profile can snap the correct mirror/extend roles back onto the correct physical panels when macOS scrambles them.

---

## Global Constraints (inherited from the main plan)

- **Core purity:** `DejaViewCore` MUST remain Foundation-only. All CoreGraphics work stays in `DejaViewSystem`.
- **Identity rule:** identity is ALWAYS `DisplayUUID` from `CGDisplayCreateUUIDFromDisplayID`; the ephemeral `CGDirectDisplayID` is resolved fresh at read/apply time and never persisted.
- **Build env (this machine):** bare Command Line Tools with broken libc++ — prefix every swift command with `CPLUS_INCLUDE_PATH=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/usr/include/c++/v1`. swift-testing is a test-only dependency; each `@Test` emits an unavoidable deprecation warning.
- **Gated hardware tests:** integration tests stay behind `DEJAVIEW_HW_TEST=1` via the `.enabled(if:)` ConditionTrait (NOT `#require`, which records a failure rather than skipping in swift-testing 0.99.0).
- **Test framework:** Swift Testing. Commit style: conventional-commit prefixes, one logical commit per task.

---

## CoreGraphics facts & uncertainties to confirm on hardware

These drive the design; confirm each against the installed SDK during implementation (the CG-adapter caveat from the parent plan applies):
- `CGGetOnlineDisplayList(_ maxDisplays:_ onlineDisplays:_ displayCount:)` — same two-call (count, then fill) pattern as `CGGetActiveDisplayList`; returns online displays **including** hardware-mirrored secondaries.
- `CGDisplayMirrorsDisplay(id)` returns the master's `CGDirectDisplayID`, or `kCGNullDirectDisplay` (0) if the display shows its own content. Already used by the reader.
- **Uncertain — mode of a mirrored panel:** `CGDisplayCopyDisplayMode(mirroredID)`. Evidence (`system_profiler`) shows a mirrored VX2476 still reporting its own native resolution (3840×2400 / "UI looks like 1920×1200"), so it likely returns the panel's own mode — **confirm**.
- **Uncertain — bounds/origin of a mirrored panel:** `CGDisplayBounds(mirroredID)` likely returns the master's origin (shared visual space). Under mirroring the secondary's origin is not independently meaningful — the restore path must not depend on it.
- **Uncertain — applying mirror within one transaction:** how `CGConfigureDisplayMirrorOfDisplay`, `CGConfigureDisplayWithDisplayMode`, and `CGConfigureDisplayOrigin` interact when staged together in one `CGBeginDisplayConfiguration…CGCompleteDisplayConfiguration` transaction, especially for a panel transitioning mirror↔extend. **Confirm op ordering on hardware.**

---

## Task M1: PlanBuilder — mirror-aware op generation (pure Core, TDD)

**Rationale:** A display that should be *mirrored* adopts its master's framebuffer, so setting an independent mode/origin on it is meaningless (and may conflict). A display transitioning *mirrored → extended* must be un-mirrored before it can take its own mode/origin. Encode this in the pure diff so it is exhaustively unit-tested before any hardware work.

**Files:**
- Modify: `Sources/DejaViewCore/PlanBuilder.swift`
- Modify: `Tests/DejaViewCoreTests/PlanBuilderTests.swift`

**Interfaces (unchanged public surface):** `PlanBuilder.plan(from:to:) -> Plan` — same signature; refined op selection & ordering.

**Behavior changes:**
- When a target display has `mirrorOf != nil` (should be mirrored): emit `setMirror(uuid, of: master)` and **skip** `setMode`/`setOrigin` for that display (its mode/origin are the master's under mirroring). Still emit `setMode` only if genuinely needed before mirroring? Default: skip — confirm on hardware in M4.
- When a target display has `mirrorOf == nil` but is currently mirrored: emit `unsetMirror(uuid)` **before** `setMode`/`setOrigin` for that display.
- **Op ordering (revised):** `unsetMirror` ops → `setMode` ops → `setOrigin` ops → `setMirror` ops → `setMain`. (Free panels from mirroring first; establish independent modes/origins; then attach mirrors; main last.) This supersedes the parent plan's `setMode → mirror → setOrigin → setMain` order. Document the rationale in-code.

- [ ] **Step 1:** Write failing tests covering: (a) extended→mirrored target emits only `setMirror` (no mode/origin) for that display; (b) mirrored→extended target emits `unsetMirror` ordered before `setMode`/`setOrigin`; (c) the **identical-monitor role swap**: from {A extended, B mirrored} to {A mirrored, B extended}, assert the ops un-mirror B, set B's mode+origin, and mirror A — in the revised order; (d) regression: the existing extend-only and mode/origin/main tests still pass under the new ordering (update expected order where the order changed).
- [ ] **Step 2:** Run `--filter PlanBuilderTests` → RED.
- [ ] **Step 3:** Implement the refined selection + ordering in `PlanBuilder`.
- [ ] **Step 4:** `--filter PlanBuilderTests` → GREEN, then full `swift test` → no regressions.
- [ ] **Step 5:** Commit `feat: make PlanBuilder mirror-aware (skip mode/origin for mirrored target; unmirror-first ordering)`.

---

## Task M2: QuartzDisplayReader — enumerate ALL online displays

**Files:**
- Modify: `Sources/DejaViewSystem/QuartzDisplayReader.swift`
- Modify: `Tests/DejaViewSystemTests/IntegrationTests.swift` (gated)

**Change:** replace `CGGetActiveDisplayList` with `CGGetOnlineDisplayList` (both the count and fill calls). Everything downstream (UUID via `CGDisplayCreateUUIDFromDisplayID`, `mirrorOf` via `CGDisplayMirrorsDisplay`, mode via `CGDisplayCopyDisplayMode`, `isBuiltin`, `isMain` via `CGMainDisplayID`) stays — but now the mirrored panel is included, with `mirrorOf` pointing at its master's UUID.

**Handle the mirrored panel:** for a display whose `CGDisplayMirrorsDisplay != 0`, set `mirrorOf` = master's UUID and capture its own mode (per the CG note; confirm on hardware). Its `origin` may equal the master's — that's acceptable; the restore path relies on `setMirror`, not origin.

- [ ] **Step 1:** Swap to `CGGetOnlineDisplayList`; build (`swift build`) to confirm the CG signature compiles on the installed SDK.
- [ ] **Step 2:** Extend the gated `IntegrationTests` with a check (runs only under `DEJAVIEW_HW_TEST=1`) that, when a mirror is present, `currentState().displays` includes a display with `mirrorOf != nil` whose master resolves to another present UUID. Keep it a no-op skip when the env var is unset.
- [ ] **Step 3:** `swift build` + non-gated `swift test` (hardware tests skip) → green.
- [ ] **Step 4:** Commit `fix: read all online displays so hardware-mirrored panels are visible`.

**Note:** true runtime behavior (does the mirrored panel now appear, with correct UUID/mode) is proven at Task M4, not here.

---

## Task M3: QuartzDisplayApplier — resolve & apply across online displays

**Files:**
- Modify: `Sources/DejaViewSystem/QuartzDisplayApplier.swift`

**Changes:**
- `liveDisplayIDsByUUID()` must enumerate via `CGGetOnlineDisplayList` (not active), so mirrored panels are resolvable UUID→`CGDirectDisplayID` at apply time.
- Verify the mirror ops apply correctly: `setMirror` → `CGConfigureDisplayMirrorOfDisplay(config, id, masterID)`; `unsetMirror` → `CGConfigureDisplayMirrorOfDisplay(config, id, kCGNullDirectDisplay)`. These now run in the M1-revised order (unmirror-first, mirror-last) within the single begin/complete transaction.
- Keep the per-op resilient try/catch (log + skip) and the begin/complete/cancel-on-failure structure.

- [ ] **Step 1:** Swap the applier's enumeration to `CGGetOnlineDisplayList`; `swift build`.
- [ ] **Step 2:** `swift build` + non-gated `swift test` → green (behavior unproven until M4).
- [ ] **Step 3:** Commit `fix: resolve display IDs via online list so mirror ops target mirrored panels`.

---

## Task M4: Hardware verification (HUMAN REQUIRED — the real checkpoint)

> Requires Robert's dock + both VX2476 externals. This proves the fix against the reproduced failure.

- [ ] **Step 1:** `swift build -c release`; `DEJAVIEW_HW_TEST=1 swift test --filter IntegrationTests` (with env prefix) → reader returns all displays incl. the mirrored one; UUIDs stable across reads.
- [ ] **Step 2:** `swift run dejaview status` while docked in the **correct** layout → confirm it now lists **THREE** displays: built-in (main), one external `mirrors <built-in-uuid>`, one external extended at its origin. (Previously only two appeared.)
- [ ] **Step 3:** Confirm per-panel UUID stability directly: with both externals now visible, note each serial's UUID; replug a few times; verify each physical panel keeps its UUID regardless of role (expected: …165↔`D8629C5E…`, …158↔`AFB0F297…`).
- [ ] **Step 4:** `swift run dejaview save desk` in the correct layout → inspect `~/.config/dejaview/profiles.json`: 3 displays, with the mirror relationship encoded.
- [ ] **Step 5:** **Reproduce the failure, then fix it:** replug until the two monitors swap roles (mirror/extend flipped, as in cycle 3), confirm via `dejaview status` that roles are wrong, then `swift run dejaview apply desk` → the panels must snap back to the saved roles (correct monitor mirroring, correct monitor extended at the right origin). **This is the core proof.**
- [ ] **Step 6:** `swift run dejaview install`; physically induce a role-swap replug → within a few seconds the daemon auto-restores the correct roles. Check `~/Library/Logs/dejaview/dejaview.log` for one "applying profile 'desk'" then "already matches" (no loop).
- [ ] **Step 7:** Regression: confirm a plain extend-only setup (no mirror) still reads/saves/applies correctly (online list must not change behavior when there are no mirrors).
- [ ] **Step 8:** Record results; any discrepancy (op ordering, mirrored-panel mode, setMain interaction) becomes a debugging follow-up (use systematic-debugging).

---

## Open questions / decisions

- **Mirrored-target mode:** M1 currently skips `setMode` for a to-be-mirrored display. If hardware shows the secondary needs an explicit compatible mode before mirroring, revisit (emit `setMode` before `setMirror`).
- **`setMain` under mirroring:** the built-in is the mirror-set master here. Confirm `setMain`/origin-(0,0) semantics don't fight the mirror master designation.
- **Master vs secondary choice:** if a future setup mirrors two *externals* to each other (no built-in involved), confirm which panel `CGDisplayMirrorsDisplay` reports as master and that the round-trip preserves it.
- **Not in scope:** subset matching, GUI, log rotation, and the other parent-plan Minors remain future work.
