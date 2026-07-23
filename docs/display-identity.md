<!-- SPDX-License-Identifier: Apache-2.0 -->
# How DéjàView identifies displays

DéjàView's whole job is to recognize *which physical monitor is which* across
disconnects — including two monitors of the exact same make and model. That only
works if each display has a **stable identity** that survives being unplugged,
re-plugged, and handed to macOS on a different port. This document explains how
that identity is derived, why we use the mechanism we use, and the one case that
is impossible to solve.

## The identity: a CoreGraphics display UUID

Every display in a profile is keyed by a `DisplayUUID`, which comes directly from:

```
CGDisplayCreateUUIDFromDisplayID(displayID)   // e.g. AFB0F297-2EC6-E701-FF65-BA5502CEF699
```

The ephemeral `CGDirectDisplayID` (an integer that changes every reconnect) is
**never** persisted — only this UUID is. That is the entire identity model:
`~/.config/dejaview/profiles.json` stores UUIDs; the reader and applier both
resolve live displays through the same `CGDisplayCreateUUIDFromDisplayID` call, so
the keys always line up.

## What that UUID actually is (and why it works for identical monitors)

`CGDisplayCreateUUIDFromDisplayID` is opaque and undocumented, but empirically it
is **content-derived from the display's EDID** — the block of identifying data
every monitor reports (manufacturer, product code, serial number, panel model,
manufacture date, …). Crucially, it incorporates the EDID **serial**, including
the *text-descriptor* serial that lives in a descriptor block rather than the
numeric serial field.

That last detail is what makes two identical monitors distinguishable. Here is the
real data from the development rig — a MacBook Pro plus **two identical ViewSonic
VX2476-SMHD-2** externals:

| Display | `CGDisplayVendorNumber` | `CGDisplayModelNumber` | `CGDisplaySerialNumber` | `CGDisplayCreateUUIDFromDisplayID` |
|---|---|---|---|---|
| Built-in | 1552 (`APP` / Apple) | 41028 | **0** | `4B95DB79-…` |
| ViewSonic #1 | 23139 (`VSC` / ViewSonic) | 15914 | **0** | `AFB0F297-…` |
| ViewSonic #2 | 23139 (`VSC` / ViewSonic) | 15914 | **0** | `D8629C5E-…` |

Notice the two ViewSonics are **identical** by vendor, model, *and* numeric serial
(all `0`) — a naive "vendor + model + serial" identity would collide and be unable
to tell them apart. Yet `CGDisplayCreateUUIDFromDisplayID` returns **distinct,
stable** UUIDs for them, and we verified (across many real dock replugs, including
role swaps) that each UUID stays pinned to the same physical panel.

Why? Because their **raw EDIDs differ in the text-serial descriptor** (block tag
`0xFF`):

```
ViewSonic #1 EDID … 000000ff00 5943423236313730313135 38 0a …  → "YCB2617011158"
ViewSonic #2 EDID … 000000ff00 5943423236313730313136 35 0a …  → "YCB2617011165"
```

(Both also carry the product-name descriptor `0xFC` = `VX2476-SMHD-2`.) Those two
text serials — `…158` and `…165` — are the only bytes that differ, and they are
exactly what CoreGraphics uses to keep the two UUIDs distinct and stable.

## Why DéjàView does *not* roll its own EDID identity

An earlier design idea was to read the raw EDID ourselves (via IOKit) and build a
content hash, on the theory that CoreGraphics' UUID was "just" a numeric-serial
lookup that would fall back to a port-derived value for blank serials. The probe
above disproves that: CoreGraphics already reads the **text** serial and already
produces a correct, stable, content-based identity for the exact hard case
DéjàView targets.

Building our own would mean re-solving the genuinely hard part CoreGraphics
already solves internally: **mapping a raw EDID back to a specific
`CGDirectDisplayID`.** For two identical panels, the IOKit display services are as
indistinguishable by vendor/model/(numeric)serial as the CoreGraphics displays
are — so we'd have no reliable way to say "*this* raw EDID belongs to *that*
`CGDirectDisplayID`." CoreGraphics has that mapping; we don't. Re-implementing it
would be more code, more fragility, and — for any realistic hardware — **no gain**.

So DéjàView uses `CGDisplayCreateUUIDFromDisplayID` deliberately, not for lack of
effort.

## The one unsolvable case (and DéjàView's guard)

Identity requires *some* unique data in the EDID. The only situation nothing can
resolve is **two panels with byte-identical EDIDs** — same vendor, same model, and
the *same* (or blank) text serial. Two such panels are, to the operating system,
genuinely the same display; there is no physical anchor to distinguish them, and
**no software on any platform can reliably pin an arrangement to one versus the
other across a port swap.** It is not a DéjàView limitation; it's an information
limitation.

In that degenerate case, two displays resolve to the **same** `DisplayUUID`.
DéjàView detects this (`CurrentState.duplicateUUIDs`) and logs a clear warning
rather than silently mis-handling one of the panels, e.g.:

```
WARNING: multiple displays share the same identity (…) — DéjàView cannot reliably
tell them apart. See docs/display-identity.md
```

A profile saved in that state may apply to the "wrong" one of the identical pair;
everything else continues to work normally.

## Inspecting your own displays

To see what your displays report, the relevant CoreGraphics accessors are
`CGDisplayVendorNumber`, `CGDisplayModelNumber`, `CGDisplaySerialNumber`,
`CGDisplayUnitNumber`, and `CGDisplayCreateUUIDFromDisplayID` (in the ColorSync
framework). If a display's numeric serial is `0` but its UUID is still stable and
distinct from its twin, its distinguishing serial is in the EDID text descriptor —
exactly the ViewSonic case above.
