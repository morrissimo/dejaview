# DéjàView — Design Spec

**Date:** 2026-06-29
**Status:** Approved (pre-implementation)
**Tagline:** your displays, right where you left them

> **Historical document.** This is the original design spec, kept for provenance. Some specifics are now out of date — notably the license: DéjàView shipped under **Apache-2.0**, not the MIT referenced below (see [`LICENSE`](../../LICENSE)).

## Problem

On macOS, multi-display arrangements are not reliably restored when a dock /
external displays are reconnected. Docks frequently re-enumerate monitors in a
different order or hand them to macOS differently on each reconnect, so macOS
treats the setup as new and falls back to a default arrangement. Setups that mix
mirroring and extension (e.g. external #1 mirrors the built-in display, external
#2 is an extended desktop) are especially fragile.

Native macOS offers no reliable fix. Existing tools (e.g. BetterDisplay) gate the
auto-restore behavior behind a paid tier. DéjàView is an open-source,
zero-touch alternative.

### Target environment (author's machine)

- 2019 16" MacBook Pro (Intel i9-9980HK)
- macOS 26.5.1
- Dock with 2 external displays; built-in display also active
- Working layout: external #1 mirrors built-in, external #2 extended

Intel Macs support all the required display APIs on every macOS version; Apple
Silicon requires Ventura+ for live disconnect/reconnect (not a constraint here,
but worth noting for the OSS audience).

## Goals

- **Zero-touch restore.** On reconnect, the correct arrangement is reapplied
  automatically, with no user interaction.
- **Multiple setups.** Remember any number of named profiles, each keyed to an
  exact set of connected displays, and auto-match on reconnect.
- **Heavily testable.** The interesting logic must be unit-testable without real
  hardware. This is a hard guardrail, and it drives the architecture.
- **Open source quality.** Clean Swift, MIT license, CI, README.

## Non-Goals (v1 — YAGNI)

- Menu-bar / GUI app. The core is built UI-agnostic so a GUI can wrap it later,
  but v1 ships headless daemon + CLI only.
- Subset/superset matching (apply a profile when *some* of its displays are
  present). v1 requires an exact display-set match.
- Auto-detecting which arrangement is "correct." Capture is always explicit
  (`dejaview save <name>`).
- HDR/brightness/DDC control and other BetterDisplay-style features. Scope is
  arrangement (position + resolution/mode + mirroring + main display) only.

## Decisions (locked during brainstorming)

| Decision | Choice | Rationale |
|---|---|---|
| Build path | Pure Swift from the start | No throwaway code; build the real foundation |
| Profile model | Multiple, auto-matched by display-set fingerprint | Handles desk/home/travel setups |
| App shape | Headless daemon + CLI now; GUI later | Smallest Swift surface, maximally testable |
| Architecture | Ports & Adapters (hexagonal) | Only structure that yields real test coverage |
| Capture | Explicit (`dejaview save <name>`) | Predictable, testable; no magic guessing |
| Matching | Exact display-set match (by stable UUID) | Simplest correct behavior for v1 |

## Architecture — Ports & Adapters

The codebase is split into a pure core and thin system adapters. The dependency
arrow points one way: CLI → System adapters → (implement protocols owned by) →
Core. The core imports nothing platform-specific.

```
dejaview/
├── Package.swift
├── Sources/
│   ├── DejaViewCore/          # PURE. no CoreGraphics import. 100% tested.
│   │   ├── Display.swift          # DisplayUUID, Display, DisplayMode
│   │   ├── Arrangement.swift      # per-display origin + mode + mirrorOf
│   │   ├── Profile.swift          # name, fingerprint, arrangement (Codable)
│   │   ├── Fingerprint.swift      # Set<DisplayUUID> identity + matching
│   │   ├── Plan.swift             # ordered ops: setMode/setOrigin/mirror/setMain
│   │   ├── DecisionEngine.swift   # decide(current, profiles) -> Decision
│   │   ├── Debouncer.swift        # burst→single trigger, injectable clock
│   │   └── Ports.swift            # the protocols (seams) the core owns
│   ├── DejaViewSystem/        # THIN adapters. imports CoreGraphics. not unit-tested.
│   │   ├── QuartzDisplayReader.swift   # CG* → CurrentState
│   │   ├── QuartzDisplayApplier.swift  # Plan → CGConfigure*
│   │   ├── ReconfigWatcher.swift       # CGDisplayRegisterReconfigurationCallback
│   │   └── SystemClock.swift
│   └── dejaview/              # CLI executable (swift-argument-parser)
│       └── *.swift                # save/list/rm/apply/status/daemon/install
├── Tests/
│   ├── DejaViewCoreTests/     # the bulk of the tests
│   └── DejaViewSystemTests/   # wiring tests w/ fakes + gated integration
└── Configuration/
    └── com.emthree.dejaview.plist   # LaunchAgent template
```

### The seams (protocols owned by Core)

Implemented by real Quartz adapters in `DejaViewSystem`, and by fakes in tests:

```
DisplayReading            → currentState() throws -> CurrentState
DisplayApplying           → apply(_ plan: Plan) throws
ReconfigurationObserving  → start(onChange:) / stop()
Clock                     → now / schedule(after:)     // for debounce
```

## Core domain model

- **`DisplayUUID`** — stable per-physical-monitor identity, obtained from
  `CGDisplayCreateUUIDFromDisplayID`. (The ephemeral `CGDirectDisplayID` is NOT
  used as identity — it changes across reconnects.)
- **`DisplayMode`** — width, height, refresh rate, scale (HiDPI).
- **`Display`** — uuid, isBuiltin, current mode, origin, mirror master (if any).
- **`Arrangement`** — for each display: origin (x, y), mode, and `mirrorOf:
  DisplayUUID?`; plus which display is main.
- **`Fingerprint`** — `Set<DisplayUUID>`. Equality is exact set equality
  (order-independent).
- **`Profile`** — `name`, `fingerprint`, `arrangement`. `Codable`.
- **`CurrentState`** — the live `[Display]` + derived fingerprint + arrangement.
- **`Plan`** — ordered list of operations to transform current → desired:
  `setMode`, `setOrigin`, `setMirror`/`unsetMirror`, `setMain`. May be empty.

## The pure heart: `DecisionEngine`

```
decide(current: CurrentState, profiles: [Profile]) -> Decision

Decision = .noMatch          // no saved profile fits these displays
         | .alreadyCorrect   // matched, but layout already right → do nothing
         | .apply(Plan)      // matched + differs → minimal change set
```

- **Match** = current display-UUID set exactly equals a profile's fingerprint.
- **`.alreadyCorrect`** is the guard that stops the daemon from fighting the user
  or looping after it applies a change.
- The Plan is the **minimal** set of ops (only the displays/attributes that
  differ), so a no-op reconnect produces `.alreadyCorrect`, not a redundant apply.

This pure function is the primary test target.

## Data flow (daemon)

```
dock plugged in
  → CG fires reconfiguration callback (a BURST of many events)
  → Debouncer collapses burst, waits ~2s of quiet (configurable)
  → DisplayReading.currentState()
  → DecisionEngine.decide(current, profiles)
       .noMatch        → log, do nothing
       .alreadyCorrect → log, do nothing
       .apply(plan)    → DisplayApplying.apply(plan)
  → apply causes MORE callbacks → next decision = .alreadyCorrect → no loop
```

**Loop prevention:** (1) decisions are idempotent — after a successful apply the
layout matches the profile, so the next decision is `.alreadyCorrect`; (2) a short
**suppression window** after we apply ignores our own self-induced callbacks, as
belt-and-suspenders.

## CLI surface

```
dejaview save <name>     # snapshot current layout → profile
dejaview list            # profiles + which one matches right now
dejaview status          # current displays, fingerprint, matched profile, diff
dejaview apply [<name>]  # apply now (named, or the auto-match) — useful for testing
dejaview rm <name>
dejaview daemon          # the watch loop (what the LaunchAgent runs)
dejaview install         # write + load the LaunchAgent plist
dejaview uninstall       # unload + remove the LaunchAgent plist
```

## Persistence

- Profiles: human-readable JSON at `~/.config/dejaview/profiles.json`.
  Inspectable, diffable, git-friendly. Codable round-trip is itself a unit test.
- Logs: `~/Library/Logs/dejaview/`.
- LaunchAgent: `~/Library/LaunchAgents/com.emthree.dejaview.plist`, with
  `RunAtLoad` + `KeepAlive`, invoking `dejaview daemon`.

## Error handling (the daemon must never die)

- CG apply fails → log, leave displays as-is, optional single retry. Never crash.
- Saved display mode unavailable on reconnect → skip the mode change, still apply
  position; log a warning.
- Mirror target display missing → skip that op.
- Config missing/corrupt → treat as empty profile set, log, carry on.
- `KeepAlive` restarts the daemon if it ever does crash.

## Test strategy (the guardrail)

- **Core (exhaustive, table-driven):**
  - Fingerprint matching: set equality, order-independence, built-in in/out.
  - DecisionEngine: every case — no-match, already-correct, single- and
    multi-display diffs, mirror set/unset, main-display change, missing-mode
    fallback.
  - Debouncer with a **fake clock**: burst collapses to one trigger; quiet period
    respected; trailing events extend the window correctly.
  - Codable round-trips for Profile / config.
- **Wiring test:** a full connect→settle→decide→apply cycle using **fake**
  reader/applier/clock — asserts the applier received the correct Plan *and* that
  the post-apply callback does not cause a loop. No hardware.
- **Gated integration:** the real Quartz adapters run only behind an env flag on
  real hardware, with a short manual checklist. This is the irreducible
  "needs a real monitor" slice — deliberately kept tiny.

## Dependencies & OSS hygiene

- Only `swift-argument-parser` (Apple, well-tested) for the CLI.
- MIT license, README, GitHub Actions running `swift test` on a macOS runner.

## Open questions / future (v2+)

- Menu-bar GUI as a second front-end over the same core.
- Subset/superset fingerprint matching.
- Per-profile "lock" so manual rearranges aren't auto-reverted.
- Homebrew tap / formula for distribution.
