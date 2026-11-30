# DéjàView — Panel-Serial Display Identity (fix plan)

> **For agentic workers:** execute with superpowers:subagent-driven-development. Tasks P1–P7 are code and docs; Task P8 is the human hardware checkpoint on **both** Macs. Steps use checkbox (`- [ ]`) tracking. One logical commit per task. Do not add Claude attribution trailers to commits.

**Baseline:** `main` at `87a845e`, 70 tests green (verified 2026-11-30 on the Intel rig).

**Bug report and evidence:** `docs/display-identity-investigation.md`.

---

## Motivation

DéjàView keys every display on `CGDisplayCreateUUIDFromDisplayID`. On the Apple Silicon work Mac (M5 Pro, macOS 26.6.1) with two identical ViewSonic VX2476-SMHD-2 panels, that UUID stays with a display engine (`dispext0`/`dispext1`), and the panels change engines across re-docks. A swapped arrangement then reads as `layout already matches`, and the daemon reverts any manual correction.

The panel's EDID text serial is readable per `CGDirectDisplayID` on both architectures:

| Mac | Where the serial is |
|---|---|
| Apple Silicon (M5 Pro, 26.6.1) | `IODisplayLocation` node → `DisplayAttributes.ProductAttributes.AlphanumericSerialNumber`. No `IODisplayEDID` on that node or in the info dictionary. |
| Intel (MacBookPro16,1, 26.6.2) | `IODisplayEDID` (in the `CoreDisplay_DisplayCreateInfoDictionary` result and on the `IODisplayLocation` node) → `0xFF` descriptor. No `DisplayAttributes`. |

**Goal:** a profile saved with panel serials binds each saved display to the physical panel, so a swap produces `.apply`, not `.alreadyCorrect`.

---

## Design (as amended in review)

The reviewed proposal is approved with these changes. Each one exists because the code requires it.

1. **Matching is a binding, not set equality.** A legacy profile holds `{U1, U2}`; live displays would hold panel keys. `profiles.first { $0.fingerprint == fingerprint }` (`DecisionEngine.swift:11`, `ApplyCommand.swift:24`, `ListCommand.swift:17`) can never equate them, so "legacy still matches" is impossible with a `DisplayKey` enum in `Fingerprint`. Worse, if a mismatched profile ever reached `PlanBuilder`, `current.state(for:)` (`PlanBuilder.swift:25`) returns nil for every display, the plan is never empty, and the daemon applies on every settle (`Daemon.swift:13-21` — idempotency is the only loop guard).
   **Rule:** the *stored* entry decides how it binds. An entry with a `panel` binds only to a live display with an equal `panel`. An entry without one (legacy, or a display with no serial such as the built-in) binds to the live display with the same CG UUID. A profile matches when every entry binds to a distinct live display and the counts are equal.
2. **No UUID fallback for panel entries.** If a panel entry's serial is not readable on some boot, the profile does not match and the daemon does nothing. Falling back to the stored UUID would re-create this bug on Apple Silicon.
3. **Plans stay in live CG-UUID space; the applier does not change.** The binder rewrites the saved arrangement into the UUIDs of the *current snapshot*. `Arrangement`, `Plan`, `PlanBuilder` and `QuartzDisplayApplier` keep `DisplayUUID`. This removes the "reader and applier must agree" hazard: only the reader reads serials. Cost: if engines swap in the milliseconds between read and apply, one apply hits the wrong panel; that swap fires a reconfiguration event, and the next settle re-binds and corrects it.
4. **File format: one optional field.** `DisplayState` gains `panel` (optional). `uuid`, `mirrorOf` and `fingerprint` stay as they are. Inside a profile the UUID is a local handle (it is what `mirrorOf` refers to). Synthesized `Codable` reads old files (missing key → nil), and a v1.0.x binary still reads new files (unknown key ignored). No custom codec.
5. **Serial hygiene lives in Core and is list-level.** Trim; reject empty, non-printable, and all-zero serials. If two connected displays of the same model end up with the same serial, drop the serial from both (they fall back to CG UUID) and warn.
6. **Diagnostics travel in `CurrentState`.** `Env.reader()` has no log sink (`Environment.swift:27`), and the applier's sink is stderr → `dejaview.err.log` (`Environment.swift:28`), which nobody reads. The daemon logs through its own `log` closure.
7. **Vendor/product come from `CGDisplayVendorNumber` / `CGDisplayModelNumber` on both architectures**, so one `profiles.json` means the same thing on both Macs.
8. **Never auto-convert a legacy profile** (unchanged from the proposal).
9. **Refuse ambiguous UUID-bound profiles (decided by Robert, 2026-11-30).** An entry is *ambiguous* when it binds by CG UUID to a live display that (a) has a panel serial and (b) shares its model with at least one other live display. In that situation the CG UUID may belong to either twin (Apple Silicon), so applying could be silently wrong, and the daemon would revert the user's manual fix. Matching profiles with any ambiguous entry are skipped; if no non-ambiguous profile matches, the decision is `.needsResave(profileName:)` naming the first refused one: nothing is applied, and the re-save message appears in `dejaview.log`, `status` and `apply`. (Skipping rather than stopping matters: if the user answers a refusal by saving under a *new* name, `upsert` appends it after the refused one — `ProfileService.swift:13-20` — and a stop-at-first rule would block it forever.) Cost: Robert's working Intel `desk` profile also stops until re-saved (one `dejaview save desk`). Displays without a model (all existing test fakes) and UUID-bound entries whose model is unique (for example, the built-in or a single external) are not ambiguous; they keep matching by UUID with the soft re-save hint. Side benefit: because a refused profile is never applied, the user can fix a swapped layout by hand and run `dejaview save <name>` directly; no `rm` dance.

### Types

```swift
// DejaViewCore/Display.swift
public struct DisplayModelID: Hashable, Codable, Sendable { public let vendor: Int; public let product: Int }
public struct PanelID: Hashable, Codable, Sendable { public let vendor: Int; public let product: Int; public let serial: String }

public struct Display {            // existing fields unchanged
    public let model: DisplayModelID?   // new, init default nil
    public let serial: String?          // new, init default nil — already normalized/de-duplicated
    public var panel: PanelID? { get }  // model + serial, or nil
}

// DejaViewCore/Arrangement.swift
public struct DisplayState { public let panel: PanelID? }   // new, init default nil, copied from Display

// DejaViewCore/CurrentState.swift
public struct CurrentState {
    public let panelIdentityUnavailable: Bool               // new, init default false
    public var indistinguishableModels: [DisplayModelID] { get }
}

// DejaViewCore/PanelIdentity.swift (new)
public enum EDID { public static func textSerial(_ bytes: [UInt8]) -> String? }
public enum PanelIdentity {
    public static func normalize(_ raw: String?) -> String?
    public static func effectiveSerials(_ raw: [(model: DisplayModelID?, serial: String?)]) -> [String?]
}

// DejaViewCore/ProfileMatcher.swift (new)
public enum ProfileMatcher {
    /// The saved arrangement rewritten into the live snapshot's UUIDs; nil if any entry cannot bind.
    public static func bind(_ saved: Arrangement, to current: CurrentState) -> Arrangement?
    public static func matches(_ profile: Profile, _ current: CurrentState) -> Bool
    /// Entries bound by CG UUID although the live display now has a panel serial.
    public static func uuidBoundCount(_ profile: Profile, _ current: CurrentState) -> Int
    /// Subset of the above whose live display shares its model with another live display (design item 9).
    public static func ambiguousCount(_ profile: Profile, _ current: CurrentState) -> Int
}

// DejaViewCore/Decision.swift
public enum Decision { /* existing cases */ case needsResave(profileName: String) }
```

---

## Global Constraints

- **Core purity:** `DejaViewCore` stays Foundation-only. `dlsym`, CoreGraphics and IOKit live in `DejaViewSystem`.
- **Build env (CommandLineTools-only Mac):** prefix every swift command with `CPLUS_INCLUDE_PATH="$(xcrun --show-sdk-path)/usr/include/c++/v1"`. Below, `swift …` means the prefixed form.
- **Platform floor:** macOS 13. Nothing in this plan may hard-link a private symbol; `dlsym` only.
- **Test framework:** Swift Testing. Tests are module-level functions, so every new test name must be unique in its target. New `Display(...)` parameters have defaults so existing tests compile untouched.
- **Gated hardware tests:** `.enabled(if:)` on `DEJAVIEW_HW_TEST=1`, as in `IntegrationTests.swift:9-12`.
- **Public repo:** do not commit a full EDID of the built-in panel; its extension block contains a panel serial. Base block (128 bytes) only.

---

## Gate G0 (HUMAN, before P3): mirrored-twin serial on Intel

With both ViewSonics on the Intel rig and one external hardware-mirroring the built-in, run the throwaway probe (`probe2.swift`, secret gist `d1b9bff65403574fecfee2972b937271`). Both externals must report their serial. If the mirrored one shows no serial, a re-saved profile would hold one panel entry and one UUID entry, a role-swap replug would give `.noMatch`, and today's working Intel mirror restore would silently stop — stop and redesign the mirrored case before P3.

**Result 2026-11-30 16:03 UTC — PASS (one role assignment).** `AFB0F297` / `YCB261701158` mirroring the built-in (`CGDisplayMirrorsDisplay` = built-in ID) still reports its serial from both the info-dictionary EDID and the node EDID; `D8629C5E` / `YCB261701165` extended, serial present. Not yet seen: the swapped role (`…165` mirroring). P8's role-swap replug covers it.

---

## Task P1: Core types and backward-compatible profile format

**Files:**
- Modify: `Sources/DejaViewCore/Display.swift`, `Sources/DejaViewCore/Arrangement.swift`
- Create: `Tests/DejaViewCoreTests/PanelIdentityTypesTests.swift`

- [ ] **Step 1:** Write failing tests:
  - `panelIsNilWithoutSerialOrModel` — `Display` with model but no serial, and with serial but no model, both give `panel == nil`.
  - `panelCombinesModelAndSerial`.
  - `displayStateCopiesPanelFromDisplay` — via `Arrangement(from:)`.
  - `legacyProfileJSONDecodesWithNilPanel` — decode this literal (the v1.0.x shape) and expect `arrangement.displays[0].panel == nil`, uuid `U1`:
    ```json
    [{"name":"desk","fingerprint":{"uuids":[{"rawValue":"U1"}]},"arrangement":{"displays":[{"uuid":{"rawValue":"U1"},"mode":{"width":1920,"height":1080,"refreshHz":100,"scale":1},"origin":{"x":0,"y":0},"isMain":true}]}}]
    ```
  - `profileWithPanelRoundTrips`.
  - `encodedProfileKeepsLegacyUUIDKeys` — encode a panel profile, parse with `JSONSerialization`, expect `arrangement.displays[0].uuid.rawValue` and `fingerprint.uuids` present (an old binary must still decode it).
- [ ] **Step 2:** `swift test --filter PanelIdentityTypesTests` → RED (does not compile).
- [ ] **Step 3:** Add `DisplayModelID`, `PanelID`; add `model`/`serial` (defaulted, last in `Display.init`) and computed `panel`; add `panel` (defaulted, last in `DisplayState.init`); `DisplayState.init(_ display:)` passes `display.panel`. Update the `DisplayUUID` doc comment: it is the CoreGraphics UUID, not a per-panel identity.
- [ ] **Step 4:** `swift test` → all green (70 existing + new).
- [ ] **Step 5:** Commit `feat: add panel identity types and optional panel field on saved displays`.

---

## Task P2: EDID text-serial parser and serial hygiene (pure Core)

**Files:**
- Create: `Sources/DejaViewCore/PanelIdentity.swift`
- Create: `Tests/DejaViewCoreTests/PanelIdentityTests.swift`

**Parser rules:** require ≥128 bytes and the header `00 FF FF FF FF FF FF 00`. Read the four 18-byte descriptors at offsets 54, 72, 90, 108. A serial descriptor starts `00 00 00 FF 00`; bytes 5–17 are ASCII, ended by `0x0A`, padded with `0x20`. Return the first one, passed through `normalize`. Ignore extension blocks and the checksum.

**`normalize`:** trim whitespace, newlines and NULs. Return nil if the result is empty, contains a byte outside `0x20…0x7E`, or consists only of `0` characters.

**`effectiveSerials`:** normalize each; then for each `(model, serial)` pair that occurs more than once, set the serial to nil for all of them. A nil model always yields a nil serial (no `PanelID` can be built without a model).

**Fixtures:**
- Real, built-in base block from the Intel rig (128 bytes, no `0xFF` descriptor) — expect nil:
  `00ffffffffffff00061044a000000000241d0104b5221678020f81ae5243b0260d505400000001010101010101010101010101010101e7910050c08037700820980859d71000001a000000fc00436f6c6f72204c43440a20202000000010000000000000000000000000000000000010000000000000000000000000000001ab`
- Real ViewSonic descriptors (from `docs/display-identity.md:54-55`): `000000ff00594342323631373031313538 0a` → `YCB261701158`; `…3136350a` → `YCB261701165`. Until Step 6, splice each into the fixture above at offset 72 (replacing the `0xFC` descriptor) to make a full block.

- [ ] **Step 1:** Write failing tests: `edidBuiltinBaseBlockHasNoTextSerial` (also `#expect(bytes.count == 128)`), `edidViewSonicDescriptorDecodes158`, `…165`, `edidSerialFoundInAnyOfFourDescriptorSlots`, `edidRejectsShortOrHeaderlessData`, `edidIgnoresExtensionBlockBytes` (256-byte input), `normalizeTrimsPaddingAndNewline`, `normalizeRejectsEmptyAllZeroAndNonPrintable` (`""`, `"   "`, `"0"`, `"000000000000"`, `"AB\u{01}C"`), `effectiveSerialsDropsDuplicatesWithinSameModel`, `effectiveSerialsKeepsSameSerialAcrossDifferentModels`, `effectiveSerialsNilModelGivesNil`.
- [ ] **Step 2:** `swift test --filter PanelIdentityTests` → RED.
- [ ] **Step 3:** Implement `EDID.textSerial`, `PanelIdentity.normalize`, `PanelIdentity.effectiveSerials`.
- [ ] **Step 4:** `swift test` → green.
- [ ] **Step 5:** Commit `feat: parse EDID text serial and normalize panel serials`.
- [x] **Step 6 (at P8, with the ViewSonics attached to the Intel rig):** replace the spliced fixtures with the two real 128-byte base blocks (`ioreg -l -w0 | grep IODisplayEDID`, first 256 hex chars each). Commit `test: use real ViewSonic EDID fixtures`. — Done 2026-11-30. The decode tests use the real blocks; the 18-byte descriptors stay for the slot and extension tests, and a new test checks that they match the real blocks' bytes.

---

## Task P3: ProfileMatcher and DecisionEngine

**Files:**
- Create: `Sources/DejaViewCore/ProfileMatcher.swift`
- Modify: `Sources/DejaViewCore/DecisionEngine.swift`, `Sources/DejaViewCore/Decision.swift`, `Sources/DejaViewCore/Daemon.swift` (handle the new case: log `profile 'X' was saved before panel serials and cannot tell same-model displays apart — not applying it. Fix the layout, then run: dejaview save X (same name) or dejaview rm X`; this minimal handling keeps the switch exhaustive, P4 adds the rest)
- Modify: `Sources/dejaview/StatusCommand.swift` — its `switch` over `Decision` (`StatusCommand.swift:22-26`) is exhaustive and `swift test` builds this target. Add the minimal `case .needsResave(let n): print("Decision: profile '\(n)' needs re-saving.")`; P6 adds the refusal text.
- Create: `Tests/DejaViewCoreTests/ProfileMatcherTests.swift`
- Modify: `Tests/DejaViewCoreTests/DecisionEngineTests.swift` (add tests only)

**`bind` algorithm:** walk `saved.displays` in order. For each entry, pick the first live display not yet taken where `entry.panel != nil ? live.panel == entry.panel : live.uuid == entry.uuid`. If none, return nil. Then emit a `DisplayState` per entry with `uuid` = the bound live UUID, `panel` = the live panel, `mode`/`origin`/`isMain` from the entry, and `mirrorOf` translated through the same entry→live map (a `mirrorOf` that names no entry in the profile → return nil). `matches` = counts equal and `bind != nil`.

**`ambiguousCount`:** entries without `panel` whose bound live display has non-nil `panel` and whose live `model` is shared by ≥2 live displays.

**`DecisionEngine.decide`:** first profile where `matches` **and** `ambiguousCount == 0`; if none, but some profile `matches` with `ambiguousCount > 0` → `.needsResave(profileName:)` for the first such profile (no plan); else `.noMatch`. For the chosen profile, plan = `PlanBuilder.plan(from: current.arrangement, to: bound)`. Never call `PlanBuilder` with an unbound arrangement.

- [ ] **Step 1:** Write failing tests. Use a helper `d(uuid:, serial:, x:, main:)` with model `DisplayModelID(vendor: 23139, product: 15914)`.
  - `swappedPanelsProduceApply` — **the bug.** Saved: `U1`/`…158` at (0,0) main, `U2`/`…165` at (1920,0). Live: `U1`/`…165` at (0,0) main, `U2`/`…158` at (1920,0). Expect `.apply("home-desk", Plan(ops: [.setOrigin(U1, (1920,0)), .setMain(U2)]))`.
  - `correctPanelsAreAlreadyCorrect` — same profile, live un-swapped → `.alreadyCorrect`.
  - `panelProfileMatchesWhenCGUUIDsChange` — live UUIDs are `X1`/`X2`, same serials → matches; plan ops name `X1`/`X2`.
  - `legacyProfileOnSameModelPanelsNeedsResave` — saved without panels, live twins with serials (swapped or not) → `.needsResave("home-desk")`; `uuidBoundCount == 2`, `ambiguousCount == 2`.
  - `legacyProfileWithUniqueModelsStillMatches` — saved without panels; live built-in (no serial) + one external with a serial, different models → `.alreadyCorrect`/`.apply` as today; `uuidBoundCount == 1`, `ambiguousCount == 0`.
  - `legacyProfileOnTwinsWithoutSerialsStillMatches` — twins, neither has a serial (the unsolvable case) → binds by UUID as today; `ambiguousCount == 0` (the P4 guard warns instead).
  - `refusedProfileIsSkippedForCleanMatch` — refused legacy profile first, a panel-keyed profile second that also matches → decision uses the second.
  - `needsResaveNamesFirstRefusedWhenNothingElseMatches` — two refused profiles, nothing clean → `.needsResave` for the first.
  - `panelEntryDoesNotFallBackToUUID` — saved with panels, live has same UUIDs but `serial: nil` → `.noMatch`.
  - `mixedProfileBindsBuiltinByUUIDAndExternalsByPanel` — built-in (no serial) + two panels, externals swapped → `.apply`; `uuidBoundCount == 0`.
  - `twoEntriesCannotBindTheSameLiveDisplay` → `.noMatch`.
  - `mirrorOfIsTranslatedToLiveUUID` — saved `U2`/`…165` mirrors `U1`/`…158`; live swapped (`U1`/`…165`, `U2`/`…158`) → the bound entry for `…165` has `uuid == U1` and `mirrorOf == U2`. Also `mirrorOfUnknownEntryFailsToBind`.
  - `extraOrMissingLiveDisplayIsNoMatch`.
  - `bindAllowsSupersetButMatchesDoesNot` — `bind` non-nil with an extra live display, `matches` false (named `apply` relies on this).
- [ ] **Step 2:** `swift test --filter ProfileMatcherTests` → RED.
- [ ] **Step 3:** Implement `ProfileMatcher`; switch `DecisionEngine` to it.
- [ ] **Step 4:** `swift test` → green. The four existing `DecisionEngineTests`, `DaemonTests` and `DaemonWiringTests` must pass **unmodified** (their fakes have no model, so item 9 never fires for them); if one needs editing, stop — the binder changed legacy behavior beyond item 9.
- [ ] **Step 5:** Commit `fix: bind saved displays to panels by serial instead of comparing UUID sets`.

---

## Task P4: Guard, diagnostics and daemon logging

**Files:**
- Modify: `Sources/DejaViewCore/CurrentState.swift`, `Sources/DejaViewCore/Daemon.swift`
- Modify: `Tests/DejaViewCoreTests/CurrentStateTests.swift`, `Tests/DejaViewCoreTests/DaemonTests.swift` (add tests only)

**Behavior:**
- `CurrentState.indistinguishableModels`: models (non-nil) shared by ≥2 displays where at least one has `serial == nil`. Sorted by vendor, then product. `duplicateUUIDs` stays.
- `CurrentState.init(displays:panelIdentityUnavailable: = false)`.
- `Daemon.handleSettled()`:
  - If `indistinguishableModels` is non-empty, log `WARNING: N displays of the same model (vendor V, product P) cannot be told apart by serial — falling back to the CoreGraphics UUID, which may move between them. See docs/display-identity.md`.
  - If `panelIdentityUnavailable`, log once per daemon lifetime: `WARNING: panel serials are unavailable on this system — identifying displays by CoreGraphics UUID only`.
  - `.needsResave`: log the refusal line from P3 on every settle that produces it (settles are rare, and each one is a moment the user may be wondering why nothing happened).
  - When an `.alreadyCorrect`/`.apply` profile has `uuidBoundCount > 0` (non-ambiguous, e.g. a single external), log once per profile name per daemon lifetime: `profile 'X' identifies N display(s) by CoreGraphics UUID although a panel serial is available — re-save it while the layout is physically correct (docs/display-identity.md#migrating-a-profile)`.
  - To learn which profile matched in the `.alreadyCorrect`/`.apply` cases, look it up by the name in the `Decision`.

- [ ] **Step 1:** Write failing tests: `indistinguishableWhenSameModelAndOneLacksSerial`, `distinguishableWhenSameModelAndBothHaveSerials`, `displaysWithoutModelNeverTripGuard` (keeps every existing fake quiet), `daemonWarnsOnIndistinguishableModels`, `daemonLogsPanelIdentityUnavailableOnlyOnce` (two settles, one line), `daemonHintsLegacyProfileOncePerName` (two settles, one line; non-ambiguous legacy profile), `daemonDoesNotHintForPanelProfile`, `daemonRefusesAmbiguousLegacyProfileWithoutApplying` (fake applier records zero applies; log has the refusal line).
- [ ] **Step 2:** `swift test --filter "CurrentStateTests|DaemonTests"` → RED.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → green.
- [ ] **Step 5:** Commit `feat: warn on same-model displays without serials and hint legacy profiles`.

---

## Task P5: PanelIdentityReader and QuartzDisplayReader (System)

**Files:**
- Create: `Sources/DejaViewSystem/PanelIdentityReader.swift`
- Modify: `Sources/DejaViewSystem/QuartzDisplayReader.swift`
- Modify: `Tests/DejaViewSystemTests/IntegrationTests.swift` (gated)

**`PanelIdentityReader` (internal):**
- Resolve `CoreDisplay_DisplayCreateInfoDictionary` once: `dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY)` then `dlsym`. Type: `@convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?`; the result is +1 (`takeRetainedValue`). Hold it in a `static let`. `symbolAvailable: Bool`.
- `rawSerial(for id) -> (serial: String?, hadLocation: Bool)`, in this order:
  1. info dictionary → `IODisplayLocation` (String). Absent → `(nil, false)`, but still try step 4 on the dictionary.
  2. `IORegistryEntryFromPath(kIOMainPortDefault, location)`; release with `defer`.
  3. Apple Silicon: node property `DisplayAttributes` → `ProductAttributes` → `AlphanumericSerialNumber` (String).
  4. Intel: `IODisplayEDID` (Data) from the info dictionary, else from the node → `EDID.textSerial`.
- No logging here. No caching of serials between calls.

**`QuartzDisplayReader.currentState()`:** for each online ID collect `model = DisplayModelID(vendor: CGDisplayVendorNumber, product: CGDisplayModelNumber)` and the raw serial; run `PanelIdentity.effectiveSerials` over the whole list; build `Display`s with `model`/`serial`. Set `panelIdentityUnavailable` when the symbol is missing, or when there is ≥1 display and none returned an `IODisplayLocation`. `uuid` and `mirrorOf` stay exactly as today (`QuartzDisplayReader.swift:29-42`).

- [ ] **Step 1:** Add gated tests: `readerSerialsAreStableAcrossReads` (two reads, same `uuid → serial` map); `sameModelPanelsGetDistinctPanelKeys` (if two displays share a model, both have non-nil, different `panel`; return early when no model is shared); `panelIdentityIsAvailableOnThisMac` (`panelIdentityUnavailable == false`).
- [ ] **Step 2:** Implement reader + integration. `swift build` — confirm the IOKit/CoreDisplay calls compile on the installed SDK under Swift 6 strict concurrency.
- [ ] **Step 3:** `swift test` (gated tests skip) → green. `DEJAVIEW_HW_TEST=1 swift test --filter IntegrationTests` on whatever is attached → green.
- [ ] **Step 4:** Commit `feat: read panel serials per display via CoreDisplay info dictionary`.

---

## Task P6: CLI

**Files:**
- Modify: `Sources/dejaview/StatusCommand.swift`, `ApplyCommand.swift`, `ListCommand.swift`, `SaveCommand.swift`

- `status`: after the UUID print `serial <S>` or `no serial`. Print the same three warnings/hints as the daemon (indistinguishable models, identity unavailable, legacy hint for the matched profile).
- `apply` (auto): first profile where `ProfileMatcher.matches`. `apply <name>`: `ProfileMatcher.bind`; nil → `ValidationError("Profile '<name>' does not match the connected displays.")`. In both forms, `ambiguousCount > 0` → `ValidationError` with the P3 refusal text; no apply. Otherwise plan from the bound arrangement, and print the soft legacy hint when `uuidBoundCount > 0`.
- `status`: for `.needsResave`, print `Decision: profile 'X' needs re-saving` plus the refusal text.
- `list`: `(matches now)` uses `ProfileMatcher.matches` (`ListCommand.swift:17`); show `(needs re-save)` instead when `ambiguousCount > 0`.
- `save`: after saving, if `indistinguishableModels` is non-empty, print the warning and say the profile is UUID-bound for those displays.

- [ ] **Step 1:** Implement. `swift build`.
- [ ] **Step 2:** `swift test` → green. `swift run dejaview status` → shows a serial state per display, no crash.
- [ ] **Step 3:** Commit `feat: show panel serials in status and bind profiles in apply/list`.

---

## Task P7: Docs

**Files:**
- Modify: `docs/display-identity.md`, `README.md` (line 12, "How matching works" ~113-116, "Known limitations" 134-152), `docs/display-identity-investigation.md` (add a "Resolution" pointer; the file is currently untracked — commit it)

Load the `nbj-write-clearly` skill for this task.

- [ ] **Step 1:** Rewrite `docs/display-identity.md`:
  - Identity is the panel serial when one is readable and unique; else the CG UUID.
  - Intel vs Apple Silicon table (where the serial is; how the CG UUID behaved). State sample sizes; do not claim the Intel UUID is panel-bound as a rule.
  - Fix lines 54-55: `YCB261701158`, `YCB261701165`.
  - Replace the "does not roll its own EDID identity" section: `IODisplayLocation` gives the per-`CGDirectDisplayID` mapping.
  - The private symbol, the `dlsym` fallback, and what the user sees when it is missing.
  - What still cannot work: same model with identical or missing serials.
  - New section **Migrating a profile**: a pre-serial profile that covers two same-model displays is refused (not applied) until re-saved; other pre-serial profiles keep matching by UUID with a hint. To migrate: arrange the displays correctly (drag in System Settings — the daemon will not revert it while the profile is refused), then `dejaview save <name>`.
- [ ] **Step 2:** Update README to match; keep it short and link to the doc.
- [ ] **Step 3:** Commit `docs: describe panel-serial identity and profile migration`.

---

## Task P8: Hardware verification (HUMAN REQUIRED)

Run on **both** Macs with both ViewSonics. Record results in the investigation doc.

**Apple Silicon (M5 Pro) — the bug:**
- [ ] `DEJAVIEW_HW_TEST=1 swift test --filter IntegrationTests` → green.
- [ ] `dejaview status` → two different serials. Check one against the panel's on-screen menu or label.
- [ ] Confirm `CGDisplayVendorNumber`/`CGDisplayModelNumber` give 23139 / 15914 here (the binder needs the same numbers as on Intel).
- [ ] With the old `home-desk` profile: `status` shows `needs re-saving`; the daemon logs the refusal and does not apply; a drag in System Settings is **not** reverted. Then migrate per the doc and inspect `profiles.json` (two `panel` entries).
- [ ] Re-dock until the engines swap (compare `status` serial ↔ UUID with the previous run). Expect `applying profile 'home-desk'` then `layout already matches`, and the physical layout correct. **This is the core proof.** Repeat ≥10 re-docks; any wrong layout with matching logs means the IORegistry serial was stale at read time — stop and debug.
- [ ] Laptop lid open: what does the built-in report (`serial …` or `no serial`)? Record it.
- [x] Undocked, lid open: `dejaview status` must not print the panel-identity-unavailable warning. If it does, restrict the flag to `!symbolAvailable`. — Tested lid-closed instead (the lid never opens in this setup); the warning fired on every undock, so the flag is now `!symbolAvailable` only. Results: `docs/display-identity-investigation.md`, "Hardware verification".

**Intel (MacBookPro16,1) — no regression:**
- [x] Gated tests green; `status` shows `YCB261701158` / `YCB261701165`, including while one external hardware-mirrors the built-in.
- [x] Old `desk` profile is refused (`needs re-saving`, expected per item 9). Re-save; role-swap replug still restores (mirror-fix plan, M4 step 5). — Results: `docs/display-identity-investigation.md`, "Hardware verification: Intel".
- [x] Do P2 Step 6 (real EDID fixtures).

**Both:**
- [ ] No apply loop: after one `applying`, the next line is `already matches`.
- [ ] Drag a display in System Settings → daemon restores it (intended behavior, unchanged).

---

## Open questions / not verified

- **macOS 13/14/15:** whether `CoreDisplay_DisplayCreateInfoDictionary` and `IODisplayLocation` exist there. Only macOS 26 was probed. The fallback keeps today's behavior if they do not.
- **Serial freshness on hot-plug (Apple Silicon):** whether `DisplayAttributes` on the `dispextN` node is already the new panel's when the 2-second debounce fires. Five reads, all at rest. P8 tests it.
- **`AlphanumericSerialNumber` for a panel with no `0xFF` descriptor:** unknown what Apple Silicon reports. Duplicate detection covers twins; nothing covers a junk value that is unique.
- **Displays without serials on Apple Silicon** still use an engine-bound UUID. Two *different-model* serial-less displays could in principle swap too. Keying those on vendor+product is a possible follow-up; out of scope.
- **Legacy profiles on same-model twins are refused until re-saved** (item 9, chosen over keeping them auto-applying). Known cost: the Intel `desk` profile also stops until re-saved, and anyone upgrading with such a profile sees no restore until they re-save.
- **Pre-existing, untouched:** `QuartzDisplayApplier.swift:22-31` treats *any* `setMode` failure, including `displayMissing`, as "mode unavailable" and continues.
- **`Fingerprint`** is now written but not used for matching. Remove it in a later format bump.
