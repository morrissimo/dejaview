# Display identity moves between two same-model panels on reconnect

## Summary

After a reconnect, the two external panels sometimes show a swapped arrangement. The daemon logs `layout already matches profile 'home-desk'` and makes no change. A manual `dejaview apply` also makes no change.

The cause is the display identity. DéjàView keys each display on `CGDisplayCreateUUIDFromDisplayID`. On this Mac, that UUID stays with a Mac display engine (`dispext0` or `dispext1`), not with a physical panel. Between reconnects, the two panels can change engines. Each UUID then points at the other panel, and the swapped arrangement looks correct to DéjàView.

The proposed fix keys each display on the EDID text serial of the panel. DéjàView can read that serial for each live display through `CoreDisplay_DisplayCreateInfoDictionary` and the IORegistry. The CG UUID stays as the fallback.

## Resolution

Addressed in PR #2 (panel-serial binding). Hardware verification passed on both Macs on 2026-11-30; see "Hardware verification" below. DéjàView now binds displays by panel serial and refuses ambiguous pre-serial profiles until they are re-saved. See [display-identity.md](display-identity.md). This document is the evidence behind that change. Its "Proposed fix" and "Workaround before the fix" sections describe the state before the fix.

A fifth read at 15:21 UTC on 2026-11-30 was still in the swapped state: `76CE38AC…` on `dispext1` with `YCB261701165`, and `9A33F85F…` on `dispext0` with `YCB261701158`. That makes the CG UUID stay with the display engine in 5 of 5 reads. The tables below record the first four.

### Hardware verification: Apple Silicon (2026-11-30, PR #2 at `f9c0a72`)

Same Mac and panels as in "Environment". The lid stayed closed throughout. The layout counts as correct when the display at (0,0) reports `YCB261701158`.

| Check | Result |
|---|---|
| Build and full test suite | Pass, 118 tests. |
| Hardware-gated tests (`DEJAVIEW_HW_TEST=1`) | Pass, 6 of 6. The mirrored-display test passed vacuously, because no display was mirrored. |
| `status` before migration | Two different serials. The old `home-desk` profile was refused as "needs re-saving". |
| Migration | While refused, a simulated drag (`CGConfigureDisplayOrigin`) was not reverted. After `dejaview save home-desk`, `profiles.json` held two `panel` entries, and the same drag was reverted in about 2 s. |
| Core proof: engine swap | Swapping the two HDMI cables at the dock forced the panels onto the other engines, twice. Both times the daemon logged `applying profile 'home-desk' (2 ops)`, then `layout already matches`, and the physical layout was correct. No wrong layout was ever reported as matching. |
| No apply loop | Every `applying` line (4 in total) was followed directly by `layout already matches`. |
| Vendor and model numbers | 23139 / 15914 for both panels, the same as on the Intel Mac. `CGDisplaySerialNumber` is 16843009 (`0x01010101`) for both. |
| Lid-closed undock | Failed at first: `status` printed the "panel serials are unavailable" warning on every undock, because the only display (a placeholder, `C8CC768E…`) has no `IODisplayLocation`. Fixed on the branch afterwards: the warning now fires only when the private symbol itself is missing. |

Observations from this run:

- **The cable swap reproduces the bug reliably.** Each CG UUID stayed with its display engine in 7 of 7 reads that day, and swapping the cables moved the panels between engines. Five natural dock cycles produced no engine swap. What flips the panels without a cable swap is still unknown.
- **The panels' power buttons don't disconnect them.** Behind this dock, a soft power-off fires no reconfiguration event, so it cannot trigger the bug.
- **There is a placeholder display.** When the Mac is lid-closed and undocked, macOS reports one external display, `C8CC768E-04A6-44CB-9AA8-84796547193D`, with no serial. No virtual-display app was running. This is probably a clamshell placeholder; not verified.
- **One read was mid-connect.** At 17:12:54 the daemon logged `no profile matches` while a `status` read just after showed both panels. The daemon's read probably caught the second panel mid-connect, and the next settle applied 2 s later. The layout was never wrong. Not verified.
- **Test tooling: re-read in a fresh process.** A process that changes the display configuration and then reads `CGDisplayBounds` without running its run loop gets stale values. A fresh process reads correctly.

### Hardware verification: Intel (2026-11-30, PR #2 at `0a87f8d`)

MacBookPro16,1, macOS 26.6.2, with the same two ViewSonic panels behind a dock. In the correct layout, `YCB261701158` hardware-mirrors the built-in and `YCB261701165` is extended to the right.

| Check | Result |
|---|---|
| Hardware-gated tests (`DEJAVIEW_HW_TEST=1`) | Pass, 6 of 6. |
| `status` | Both serials read, including from the external that hardware-mirrors the built-in (gate G0, 16:03 UTC). |
| Old `desk` profile | Refused as expected (item 9). At 16:44:27 UTC the daemon logged the re-save message and applied nothing. Re-saved with `dejaview save desk`; `profiles.json` then held two `panel` entries. |
| Role swap | With the daemon unloaded, the roles were swapped so that `YCB261701165` mirrored the built-in. `status` reported `would apply 'desk' (4 changes)`. After `dejaview install`, the daemon logged `applying profile 'desk' (4 ops)` at 18:49:29 UTC and `layout already matches profile 'desk'` at 18:49:34. `status` then showed `YCB261701158` mirroring again. |
| No apply loop | The one `applying` line was followed directly by `already matches`, with nothing after it. |

Observations from this run:

- **The Intel CG UUID stayed with its panel again.** `AFB0F297…` reported `YCB261701158` and `D8629C5E…` reported `YCB261701165` in both role assignments. The role swap was produced by swapping the two cables at the dock, so each UUID followed its panel across a port change. With July, that is three observations, not a rule.
- **The Apple Silicon Mac handled the swapped cables too.** The dock went back to the Apple Silicon Mac with the cables still swapped, and the branch build restored the correct layout there (reported by Robert; logs not captured).
- **The display mode follows the role, not the panel.** Whichever panel mirrors the built-in runs at 1920x1200; the extended one runs at 1920x1080.
- **The real EDIDs are now test fixtures.** The two ViewSonic base blocks were captured with `ioreg` after the dock returned (checksums valid). They are identical except for the `0xFF` serial descriptor at offset 72 and the checksum byte.

## Environment

| Item | Value |
|---|---|
| Mac | MacBook Pro `Mac17,9`, Apple M5 Pro |
| macOS | 26.6.1 (25G76) |
| Panels | 2 × ViewSonic VX2476-SMHD-2, HDMI, through a dock |
| Panel serials (EDID text descriptor) | `YCB261701158` (left), `YCB261701165` (right) |
| Profile | `home-desk`: the two external panels, no built-in display |
| DéjàView | Repository at `87a845e`. The build commit of the installed binary is not known. |

## Symptom

Two events show the symptom.

- **2026-08-24.** After a re-dock, the panels came up swapped. The daemon logged `layout already matches`. One more re-dock about ten minutes later gave the correct arrangement.
- **2026-11-30.** After a re-dock, the panels came up swapped. The daemon logged `layout already matches`. A manual `dejaview apply home-desk` did not correct the arrangement. A re-dock at 14:44 UTC gave the correct arrangement.

On both days, `dejaview status` printed this same output in the swapped state and in the correct state:

```text
Connected displays:
  76CE38AC-485C-4C99-96EE-917304ACA4FD [external] 1920x1080@100 at (0,0) main
  9A33F85F-BE5A-4FE1-A8E2-4B822FD8405E [external] 1920x1080@100 at (1920,0)
Decision: layout already matches 'home-desk'.
```

The saved profile puts `76CE38AC…` at (0,0) as main and `9A33F85F…` at (1920,0).

Daemon log, 2026-08-24 (UTC):

```text
[2026-08-24T12:29:26Z] no profile matches current displays
[2026-08-24T12:31:31Z] layout already matches profile 'home-desk'
[2026-08-24T12:32:18Z] no profile matches current displays
[2026-08-24T12:32:26Z] layout already matches profile 'home-desk'
[2026-08-24T12:40:57Z] no profile matches current displays
[2026-08-24T12:41:39Z] layout already matches profile 'home-desk'
```

Daemon log, 2026-11-30 (UTC):

```text
[2026-11-30T13:43:00Z] no profile matches current displays
[2026-11-30T13:43:08Z] layout already matches profile 'home-desk'
[2026-11-30T13:43:29Z] no profile matches current displays
[2026-11-30T13:43:42Z] layout already matches profile 'home-desk'
[2026-11-30T13:45:17Z] applying profile 'home-desk' (1 ops)
[2026-11-30T13:45:19Z] layout already matches profile 'home-desk'
[2026-11-30T13:54:50Z] no profile matches current displays
[2026-11-30T13:56:06Z] layout already matches profile 'home-desk'
[2026-11-30T14:44:07Z] no profile matches current displays
[2026-11-30T14:44:12Z] layout already matches profile 'home-desk'
```

`dejaview.err.log` is empty. The daemon did not crash.

## Investigation

### 1. The daemon reverts a manual correction

The CLI `apply` command prints to the terminal only. It does not write `dejaview.log` (`Sources/dejaview/ApplyCommand.swift:30-32`). The line `applying profile 'home-desk' (1 ops)` at 13:45:17 comes from `Daemon.handleSettled()`. So a layout change occurred at 13:45, and the daemon put the saved layout back. The source of that change is not confirmed. A manual drag in System Settings is the probable source.

This finding comes from the source code. The installed binary contains the same log strings, but its build commit is not verified.

The consequence: while the identity is wrong, the daemon reverts any manual correction. A drag in System Settings fires a reconfiguration event. The fingerprint still matches `home-desk`, so the daemon applies the saved layout again.

### 2. The CG UUID stays with the display engine, and the panels move

A read-only probe (Appendix A) joins each live display to its panel. For each `CGDirectDisplayID`, the probe reads the CG UUID and the position. Then it calls `CoreDisplay_DisplayCreateInfoDictionary` to get `IODisplayLocation`. The IORegistry node at that path holds `DisplayAttributes.ProductAttributes.AlphanumericSerialNumber`. A manual check of the left panel gave serial `YCB261701158`.

Reads on 2026-11-30 (UTC):

| Reads | CG UUID | Origin | Display engine | PortID | Panel serial | Physical panel | Result |
|---|---|---|---|---|---|---|---|
| 14:09, 14:40 | `76CE38AC…` | (0,0), main | `dispext1` | 209772544 | `YCB261701165` | right | swapped |
| | `9A33F85F…` | (1920,0) | `dispext0` | 209768448 | `YCB261701158` | left | |
| 14:45, 14:47 | `76CE38AC…` | (0,0), main | `dispext1` | 209772544 | `YCB261701158` | left | correct |
| | `9A33F85F…` | (1920,0) | `dispext0` | 209768448 | `YCB261701165` | right | |

What the table shows:

- Each CG UUID stayed with the same display engine in all four reads.
- `PortID` also stayed with the display engine. So `PortID` is a Mac-side value. It does not identify a physical connector on the dock.
- The two panels changed engines between 14:40 and 14:45. The re-dock at 14:44 is the only logged event between those reads.
- DéjàView saw the same UUIDs at the same origins in both states. So it reported a match in both states.

An IORegistry read on 2026-08-24, in the swapped state, showed `PortID` 209768448 with `YCB261701158`. That agrees with the 14:09 swapped state. The 2026-08-24 read did not record the CG UUID for each engine, so it is supporting evidence only.

### 3. Both panels give the same identity data, except the text serial

Both panels report the same values in these fields:

- Vendor 23139 (`VSC`), product 15914, numeric serial 16843009 (`0x01010101`), week 17, year 2026.
- IORegistry `EDID UUID`: `5A632A3E-0000-0000-1124-010380351E78`.

The only difference is the text-serial descriptor (tag `0xFF`): `YCB261701158` and `YCB261701165`.

Both CG UUIDs have the bit pattern of an RFC 4122 version 4 (random) UUID. The third group starts with `4`, and the fourth group starts with a value from `8` to `b`. A UUID that a hash makes from EDID content has this pattern by chance in 1 of 64 cases. The UUIDs in `docs/display-identity.md` (`AFB0F297-2EC6-E701-…`, `D8629C5E-917D-841E-…`) do not have the pattern.

Inference, not verified: macOS generates these two UUIDs and binds each one to a display engine, because the two panels have the same `EDID UUID`. macOS does not derive them from the text serial. `/Library/Preferences/com.apple.windowserver.displays.plist` stores the two UUIDs with origins and modes, but with no serial.

`docs/display-identity.md` says that CoreGraphics uses the text serial, and that each UUID "stays pinned to the same physical panel". The reads on 2026-11-30 contradict that statement for this Mac. The document does not give the Mac model or the macOS version of its test rig, so the cause of the difference is not known. The document also shows the decoded serials as `"YCB2617011158"` and `"YCB2617011165"`. Its own bytes decode to `YCB261701158` and `YCB261701165`.

### 4. Why `apply` and the guard cannot see the swap

- `DecisionEngine.decide` and `PlanBuilder` compare displays by `DisplayUUID`. In the swapped state, each UUID is at its saved origin, so the plan is empty.
- `QuartzDisplayApplier` gets the `CGDirectDisplayID` for each `DisplayUUID` through `CGDisplayCreateUUIDFromDisplayID` (`QuartzDisplayApplier.swift:84-96`). A non-empty plan moves the panel that holds the UUID at that time. That panel is not necessarily the saved panel.
- `CurrentState.duplicateUUIDs` (`CurrentState.swift:21-25`) gives a warning only when two displays share one UUID. Here the two UUIDs are different, so no warning occurs.

## Root cause

DéjàView uses the CG UUID as a panel identity. On this Mac, for these two panels, the CG UUID identifies a Mac display engine. On each reconnect, either panel can connect to either engine. When the panels change engines, the saved arrangement still matches by UUID, but each UUID now drives the other panel.

| Statement | Status |
|---|---|
| The CG UUIDs moved between the panels, and DéjàView reported a match before and after | Confirmed by the reads at 14:40 and 14:45 UTC |
| The CG UUID stays with the display engine | Seen in four of four reads on 2026-11-30. Not proven as a rule |
| The dock decides which panel each engine drives | Probable. Not verified |
| macOS generates the CG UUIDs because the `EDID UUID` values are the same | Inference from the version 4 pattern. Not verified |

## Proposed fix

Key each display on the panel when the panel has a text serial. Keep the CG UUID as the fallback.

1. **Read the panel serial.** Add a new file in `DejaViewSystem`, for example `PanelIdentityReader.swift`. Appendix A has a working version of this lookup.
   - Load `CoreDisplay_DisplayCreateInfoDictionary` with `dlsym` from `/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay`.
   - For each `CGDirectDisplayID`, get `IODisplayLocation` from the returned dictionary.
   - Open the node with `IORegistryEntryFromPath(kIOMainPortDefault, location)`.
   - Read `AlphanumericSerialNumber`, `ManufacturerID` and `ProductID` from `DisplayAttributes` → `ProductAttributes`.
   - If a step fails, return no serial for that display.
2. **Add a display key** in `DejaViewCore/Display.swift`.
   - Add a type, for example `DisplayKey`, with two cases: `.panel(vendor, product, serial)` and `.coreGraphics(DisplayUUID)`.
   - `Display` keeps the CG UUID and adds the key.
   - `Fingerprint`, `Arrangement`, `Plan` and `mirrorOf` use the key.
   - These source files use `DisplayUUID` today: `Arrangement.swift`, `CurrentState.swift`, `Display.swift`, `Fingerprint.swift`, `Plan.swift`, `QuartzDisplayApplier.swift`, `QuartzDisplayReader.swift`. Eleven test files also use it.
3. **Resolve the key in the applier.** In `QuartzDisplayApplier.swift:84-96`, replace `liveDisplayIDsByUUID()` with a map from key to `CGDirectDisplayID`. Build the map with the reader from step 1, so that the reader and the applier always agree.
4. **Keep old profiles readable.**
   - Decode a profile entry that has only `uuid` as `.coreGraphics`.
   - Let a legacy profile match on the CG UUID, as today.
   - When a legacy profile matches, log one line that tells the user to run `dejaview save <name>` again.
   - Do not convert a legacy entry to a panel key automatically. At conversion time, the CG UUID can point at the wrong panel, which is this defect.
5. **Widen the guard** in `CurrentState.swift`. Log a warning when two connected displays have the same vendor and product, and one or both have no text serial. DéjàView cannot tell such panels apart.
6. **Handle the private symbol.** `CoreDisplay_DisplayCreateInfoDictionary` is a private API. If `dlsym` returns nil, or `IODisplayLocation` is absent, use `.coreGraphics` for all displays. Log the fallback one time for each daemon start.
7. **Add tests.**
   - Core, with the fakes in `DejaViewTestSupport`: key equality, legacy decode, fingerprints with mixed keys, the new guard, and a swap scenario. In the swap scenario, the two serials are at each other's saved origins. The decision must be `.apply`.
   - System, hardware-gated (`DEJAVIEW_HW_TEST=1`): the reader returns two different `.panel` keys for the two panels.
8. **Correct the docs.** Update `docs/display-identity.md` and the README section "Known limitations".
   - The section "Why DéjàView does *not* roll its own EDID identity" says that the map from a raw EDID to a `CGDirectDisplayID` is not available. On this Mac, `IODisplayLocation` supplies that map.
   - Correct the decoded serials on lines 54-55.

## Workaround before the fix

- Re-dock until the panels come up correctly. On 2026-08-24 and on 2026-11-30, one more re-dock was sufficient.
- Do not drag the displays in System Settings. The daemon puts the saved layout back.
- Do not save the profile again in the swapped state. The next swap breaks it in the other direction.

## Open questions

- What decides which display engine drives which panel on reconnect? The dock, macOS, or the order of connection are possible.
- Does `CoreDisplay_DisplayCreateInfoDictionary` exist on macOS 13, the minimum supported version?
- On the test rig in `docs/display-identity.md`, does the CG UUID stay with the panel on the current macOS version?
- What caused the one-op layout change at 13:45:17 UTC?

## Appendix A: probe

Read-only. Run it from any folder with `swift probe.swift`. It needs no build and no special permissions.

<details>
<summary><code>probe.swift</code></summary>

```swift
// Read-only probe: map each online display to its CG UUID, its display engine,
// and the EDID text serial of the panel that the engine drives now.
import Foundation
import CoreGraphics
import ColorSync
import IOKit

typealias InfoFn = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?
let handle = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY)
guard let sym = dlsym(handle, "CoreDisplay_DisplayCreateInfoDictionary") else {
    fatalError("CoreDisplay_DisplayCreateInfoDictionary is not available")
}
let info = unsafeBitCast(sym, to: InfoFn.self)

func panelSerial(at location: String) -> String? {
    let entry = IORegistryEntryFromPath(kIOMainPortDefault, location)
    guard entry != 0 else { return nil }
    defer { IOObjectRelease(entry) }
    let attrs = IORegistryEntryCreateCFProperty(entry, "DisplayAttributes" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? [String: Any]
    let product = attrs?["ProductAttributes"] as? [String: Any]
    return product?["AlphanumericSerialNumber"] as? String
}

var count: UInt32 = 0
CGGetOnlineDisplayList(0, nil, &count)
var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
CGGetOnlineDisplayList(count, &ids, &count)

for id in ids {
    let uuid = CFUUIDCreateString(nil, CGDisplayCreateUUIDFromDisplayID(id)!.takeRetainedValue()) as String
    let b = CGDisplayBounds(id)
    let dict = info(id)?.takeRetainedValue() as? [String: Any]
    let location = dict?["IODisplayLocation"] as? String
    let engine = location?.split(separator: "/").dropLast().last.map(String.init) ?? "<unknown>"
    let serial = location.flatMap(panelSerial(at:)) ?? "<none>"
    print("uuid=\(uuid) origin=(\(Int(b.origin.x)),\(Int(b.origin.y))) main=\(CGDisplayIsMain(id) != 0) engine=\(engine) serial=\(serial)")
}
```

Output at 14:47 UTC on 2026-11-30, in the correct state:

```text
uuid=76CE38AC-485C-4C99-96EE-917304ACA4FD origin=(0,0) main=true engine=dispext1@90000000 serial=YCB261701158
uuid=9A33F85F-BE5A-4FE1-A8E2-4B822FD8405E origin=(1920,0) main=false engine=dispext0@B0000000 serial=YCB261701165
```

</details>
