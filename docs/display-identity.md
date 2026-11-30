<!-- SPDX-License-Identifier: Apache-2.0 -->
# How DéjàView identifies displays

DéjàView has to recognize *which physical monitor is which* across disconnects,
including two monitors of the same make and model. This document explains how it
identifies a display, what the evidence is, and which cases no software can solve.

## The identity

DéjàView identifies a display by its **panel serial** when it can read one and the
serial is unique among the connected displays. Otherwise it falls back to the
**CoreGraphics (CG) UUID**.

- **Panel serial.** The text serial from the display's EDID (the identifying data
  every monitor reports), together with the vendor and product number from
  `CGDisplayVendorNumber` and `CGDisplayModelNumber`. The serial is part of the
  physical panel, so it stays with the panel when macOS reassigns ports.
- **CG UUID.** The value of `CGDisplayCreateUUIDFromDisplayID(displayID)`, for
  example `AFB0F297-2EC6-E701-FF65-BA5502CEF699`. DéjàView never stores the
  `CGDirectDisplayID` integer, which changes on every reconnect.

`~/.config/dejaview/profiles.json` stores both for each display. The stored entry
decides how it binds on the next match:

- An entry with a panel serial binds only to a live display with the same vendor,
  product and serial. There is no UUID fallback for these entries. If the serial
  can't be read, the profile doesn't match and the daemon does nothing. When the CG UUIDs match but the serials don't, the log and `dejaview status` say: `profile 'X' has the connected displays' CoreGraphics UUIDs, but its panel serials do not match what was read (or none could be read) — not applying it`.
- An entry without a panel serial (an older profile, or a display with no readable
  serial such as a built-in) binds to the live display with the same CG UUID.

When it applies a profile, DéjàView rewrites the saved arrangement into the CG UUIDs
of the displays that are connected now, then asks macOS to move those displays.

## Why the CG UUID alone is not enough

An earlier version of DéjàView used only the CG UUID. The CG UUID behaves differently
on the two kinds of Mac we have looked at.

| | Intel Mac | Apple Silicon Mac |
|---|---|---|
| Machine and macOS | MacBookPro16,1, macOS 26.6.2 | MacBook Pro, M5 Pro, macOS 26.6.1 |
| Where the panel serial is | `IODisplayEDID` property, text descriptor tag `0xFF`. There is no `DisplayAttributes`. | `DisplayAttributes` → `ProductAttributes` → `AlphanumericSerialNumber` on the `IODisplayLocation` node. There is no `IODisplayEDID` there. |
| How the CG UUID behaved | Paired with the same two panels in July 2026 and again on 2026-11-30 | Stayed with the display engine (`dispext0` or `dispext1`) in 5 of 5 reads on 2026-11-30. The panels swapped engines across re-docks. |
| UUID bit pattern | Not RFC 4122 version 4 | RFC 4122 version 4 |

Both Macs were tested with two identical ViewSonic VX2476-SMHD-2 monitors. The
monitors' serials are `YCB261701158` and `YCB261701165`.

What these samples support, and what they don't:

- **Intel.** The UUIDs `AFB0F297-2EC6-E701-…` and `D8629C5E-917D-841E-…` appeared
  with the serials `YCB261701158` and `YCB261701165` in July 2026 and again on
  2026-11-30. That is two observations. It does not show that the Intel UUID is bound
  to the panel as a rule.
- **Apple Silicon.** When the panels changed engines, each UUID started pointing at
  the other panel. DéjàView then saw each UUID at its saved position and reported
  that the layout already matched, although the two panels were swapped. The CG UUID
  alone therefore cannot identify the panel on this Mac. The cause of the engine
  changes is not known. The dock, macOS, or the connection order are possible.
- **UUID origin.** The Apple Silicon UUIDs have the version 4 bit pattern. A UUID
  derived from EDID content would have that pattern by chance in 1 of 64 cases. That
  macOS generates these UUIDs is an inference, not something we verified.

The full evidence, including the daemon logs and a probe script, is in
[display-identity-investigation.md](display-identity-investigation.md).

The example serials in an earlier version of this document were misdecoded as
`YCB2617011158` and `YCB2617011165`. The EDID bytes decode to `YCB261701158` and
`YCB261701165`.

## How DéjàView reads the panel serial

`CGDisplayCreateUUIDFromDisplayID` doesn't expose the EDID, and the raw EDIDs of two
identical monitors can't be matched to a `CGDirectDisplayID` by vendor and model
alone. The private function `CoreDisplay_DisplayCreateInfoDictionary` supplies the
missing link: for a given `CGDirectDisplayID`, its result includes an
`IODisplayLocation` path. That path names the IORegistry node of the display, so each
live display maps to its own node, even for identical panels. DéjàView then reads the
serial from that node:

- If the node has `DisplayAttributes`, from `ProductAttributes` →
  `AlphanumericSerialNumber`.
- Otherwise, from the `0xFF` text descriptor in `IODisplayEDID`, which DéjàView
  takes from the info dictionary or from the node.

A serial is used only after cleanup. DéjàView trims it and rejects empty, non-printable
and all-zero values. A hardware-mirrored external display still reports its serial. We
observed this once, on the Intel Mac, on 2026-11-30.

### The private function

`CoreDisplay_DisplayCreateInfoDictionary` is not a public API. DéjàView loads it with
`dlsym` and does not link to it, so a missing symbol can't stop the program from
starting. We have probed it only on macOS 26. We don't know whether it exists on
macOS 13, the minimum supported version.

If the function is missing, DéjàView identifies all displays by CG UUID. It then logs
this warning once per daemon start, and `dejaview status` prints it:

```
WARNING: panel serials are unavailable on this system — identifying displays by CoreGraphics UUID only
```

On such a system, same-model displays have the Apple Silicon problem described above.

A single display that reports no location or serial (for example, the placeholder an
Apple Silicon Mac shows when it is lid-closed and undocked) does not trigger this
warning. That display is identified by CG UUID, like the built-in.

## What still cannot work

Two displays of the **same model** can't be told apart when they have identical
serials or no readable serial. Their EDIDs carry no data that differs, so no software
on any platform can pin an arrangement to one of them across a port swap.

When this happens, DéjàView drops the serial from both displays and identifies them
by CG UUID, which may move between them. It logs a warning, and `dejaview status`
and `dejaview save` print it:

```
WARNING: 2 displays of the same model (vendor 23139, product 15914) cannot be told apart by serial — falling back to the CoreGraphics UUID, which may move between them. See docs/display-identity.md
```

If two displays share one CG UUID, DéjàView warns about that separately:

```
WARNING: multiple displays share the same identity (…) — DéjàView cannot reliably tell them apart. See docs/display-identity.md
```

A profile saved in either state can apply to the wrong display of the pair. Everything
else continues to work.

## Migrating a profile

Profiles saved before panel serials existed identify displays by CG UUID only.
DéjàView never converts them automatically. At conversion time the CG UUID might
point at the wrong panel, which is the defect this change fixes. You re-save a
profile to migrate it.

What happens to an old profile depends on your displays:

- **The profile has an entry saved without a serial that binds by UUID to a display
  with a readable serial, and that display shares its model with another connected
  display.** On Apple Silicon the saved UUID might now belong to either
  panel, so applying the profile could be silently wrong. DéjàView refuses it. It
  applies nothing until you re-save. The daemon logs this, and `dejaview status` and
  `dejaview apply` print it:

  ```
  profile 'desk' was saved before panel serials and cannot tell same-model displays apart — not applying it. Fix the layout, then run: dejaview save desk (same name) or dejaview rm desk
  ```

  `dejaview status` also prints `Decision: profile 'desk' needs re-saving`.
- **Any other old profile.** It keeps matching by CG UUID, as before. When it matches
  and a panel serial is available, DéjàView adds a soft hint to the log and to
  `dejaview status`:

  ```
  profile 'desk' identifies 2 display(s) by CoreGraphics UUID although a panel serial is available — re-save it while the layout is physically correct (docs/display-identity.md#migrating-a-profile)
  ```

To migrate a refused profile:

1. Restart the daemon so it runs the new binary: `dejaview uninstall`, then
   `dejaview install`. Check that `~/Library/Logs/dejaview/dejaview.log` shows a new
   `dejaview daemon started` line. A daemon from before the upgrade keeps matching by
   CG UUID and reverts a manual drag.
2. Arrange the displays the way you want them. Drag them in System Settings if
   needed. The new daemon doesn't revert your change while the profile is refused.
3. Run `dejaview save <name>` with the same name as the old profile.

If you save the layout under a new name instead, the new profile can match, and
DéjàView skips the refused profile. If no other profile matches, you still see the
re-save message.

Running `save` or `rm` with a v1.0.x binary removes the panel serials from every
profile; re-save afterwards.

Re-save while the layout is physically correct. If you save in a swapped state, the
profile records the swapped arrangement.

## Inspecting your own displays

The CoreGraphics accessors `CGDisplayVendorNumber`, `CGDisplayModelNumber`,
`CGDisplaySerialNumber`, `CGDisplayUnitNumber` and `CGDisplayCreateUUIDFromDisplayID`
(in the ColorSync framework) show what CoreGraphics reports. The numeric serial
can be `0` or a placeholder even when the EDID has a text serial. The two ViewSonic
panels reported the same numeric serial on the Apple Silicon Mac (16843009) and `0`
on the Intel Mac.

`dejaview status` prints the panel serial that DéjàView reads for each display, or
`no serial`. The [investigation](display-identity-investigation.md#appendix-a-probe)
contains a standalone probe that joins each CG UUID to its panel serial.
