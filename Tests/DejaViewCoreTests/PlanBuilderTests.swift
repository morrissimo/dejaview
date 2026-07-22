// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

private func state(_ id: String, w: Int = 100, h: Int = 100, hz: Double = 60, scale: Double = 1,
                   x: Int = 0, y: Int = 0, mirrorOf: String? = nil, main: Bool = false) -> DisplayState {
    DisplayState(uuid: DisplayUUID(id),
                 mode: DisplayMode(width: w, height: h, refreshHz: hz, scale: scale),
                 origin: Point(x: x, y: y),
                 mirrorOf: mirrorOf.map(DisplayUUID.init),
                 isMain: main)
}

@Test func identicalArrangementsProduceEmptyPlan() {
    let a = Arrangement(displays: [state("A", main: true), state("B", x: 100)])
    let plan = PlanBuilder.plan(from: a, to: a)
    #expect(plan.isEmpty)
}

@Test func originDifferenceProducesSetOrigin() {
    let from = Arrangement(displays: [state("A", x: 0)])
    let to = Arrangement(displays: [state("A", x: 500)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setOrigin(DisplayUUID("A"), Point(x: 500, y: 0))])
}

@Test func modeDifferenceProducesSetMode() {
    let from = Arrangement(displays: [state("A", w: 1920, h: 1080)])
    let to = Arrangement(displays: [state("A", w: 2560, h: 1440)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMode(DisplayUUID("A"), DisplayMode(width: 2560, height: 1440, refreshHz: 60, scale: 1))])
}

@Test func startingMirrorProducesSetMirror() {
    let from = Arrangement(displays: [state("A"), state("B")])
    let to = Arrangement(displays: [state("A"), state("B", mirrorOf: "A")])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMirror(DisplayUUID("B"), of: DisplayUUID("A"))])
}

@Test func stoppingMirrorProducesUnsetMirror() {
    let from = Arrangement(displays: [state("A"), state("B", mirrorOf: "A")])
    let to = Arrangement(displays: [state("A"), state("B")])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.unsetMirror(DisplayUUID("B"))])
}

@Test func mainDisplayChangeProducesSetMain() {
    let from = Arrangement(displays: [state("A", main: true), state("B")])
    let to = Arrangement(displays: [state("A"), state("B", main: true)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMain(DisplayUUID("B"))])
}

// (d) The full ordering is unsetMirror→mode→origin→setMirror→main. Exercises the
// non-mirror portion with A (non-main: mode + origin change) and B (becomes main),
// confirming relative order: mode before origin before main. The main display itself
// gets no setOrigin — see mainDisplayGetsNoRedundantSetOrigin.
@Test func opsAreOrderedUnmirrorThenModeThenOriginThenMirrorThenMain() {
    let from = Arrangement(displays: [
        state("A", w: 1920, h: 1080, x: 0, main: true),
        state("B", x: 100, main: false),
    ])
    let to = Arrangement(displays: [
        state("A", w: 2560, h: 1440, x: 300, main: false),
        state("B", x: 100, main: true),
    ])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [
        .setMode(DisplayUUID("A"), DisplayMode(width: 2560, height: 1440, refreshHz: 60, scale: 1)),
        .setOrigin(DisplayUUID("A"), Point(x: 300, y: 0)),
        .setMain(DisplayUUID("B")),
    ])
}

// The main display's origin is set by setMain (which places it at 0,0), so PlanBuilder
// must not also emit a setOrigin for it.
@Test func mainDisplayGetsNoRedundantSetOrigin() {
    let from = Arrangement(displays: [state("A", x: 500, main: false)])
    let to = Arrangement(displays: [state("A", x: 0, main: true)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMain(DisplayUUID("A"))])
}

// Even an internally-inconsistent profile (main flagged but non-zero origin) must not
// produce a setOrigin that would conflict with setMain inside the transaction.
@Test func mainWithInconsistentNonZeroOriginStillSkipsSetOrigin() {
    let from = Arrangement(displays: [state("A", x: 0, main: false)])
    let to = Arrangement(displays: [state("A", x: 100, main: true)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(!plan.ops.contains(.setOrigin(DisplayUUID("A"), Point(x: 100, y: 0))))
    #expect(plan.ops.contains(.setMain(DisplayUUID("A"))))
}

@Test func displaysOnlyInTargetAreConfiguredFully() {
    // Defensive: if a target display is somehow absent from `current`, configure it from scratch.
    let from = Arrangement(displays: [state("A")])
    let to = Arrangement(displays: [state("A"), state("B", x: 100, main: false)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops.contains(.setOrigin(DisplayUUID("B"), Point(x: 100, y: 0))))
}

// --- NEW MIRROR-AWARE TESTS ---

// (a) When the target says a display should be mirrored, only setMirror is emitted —
//     setMode and setOrigin must be absent even when mode/origin differ.
@Test func mirroredTargetEmitsOnlySetMirrorNotModeOrOrigin() {
    // B currently extends at (100, 0) with 1920×1080; target says B should mirror A.
    // The mode and origin differ, but because B will be mirrored we must NOT set them.
    let from = Arrangement(displays: [state("A"), state("B", w: 1920, h: 1080, x: 100)])
    let to   = Arrangement(displays: [state("A"), state("B", w: 2560, h: 1440, x: 0, mirrorOf: "A")])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMirror(DisplayUUID("B"), of: DisplayUUID("A"))])
}

// (b) When a currently-mirrored display should become extended, unsetMirror must come
//     BEFORE that display's setMode and setOrigin ops.
@Test func unmirroredTargetEmitsUnsetMirrorBeforeModeAndOrigin() {
    // B currently mirrors A; target says B should extend with a new mode at (100, 0).
    let from = Arrangement(displays: [state("A"), state("B", w: 1920, h: 1080, x: 0, mirrorOf: "A")])
    let to   = Arrangement(displays: [state("A"), state("B", w: 2560, h: 1440, x: 100)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [
        .unsetMirror(DisplayUUID("B")),
        .setMode(DisplayUUID("B"), DisplayMode(width: 2560, height: 1440, refreshHz: 60, scale: 1)),
        .setOrigin(DisplayUUID("B"), Point(x: 100, y: 0)),
    ])
}

// (c) The identical-monitor role swap: A was extended, B was mirroring C; now A should
//     mirror C and B should extend. Verifies the full unsetMirror→origin→setMirror ordering.
@Test func identicalMonitorRoleSwapProducesCorrectOps() {
    // Before: A extends at (200, 0); B mirrors built-in C; C is main.
    // After:  A mirrors C; B extends at (200, 0); C still main.
    let from = Arrangement(displays: [
        state("A", w: 1920, h: 1080, x: 200),
        state("B", w: 1920, h: 1080, x: 0, mirrorOf: "C"),
        state("C", w: 1920, h: 1080, x: 0, main: true),
    ])
    let to = Arrangement(displays: [
        state("A", w: 1920, h: 1080, x: 0, mirrorOf: "C"),
        state("B", w: 1920, h: 1080, x: 200),
        state("C", w: 1920, h: 1080, x: 0, main: true),
    ])
    let plan = PlanBuilder.plan(from: from, to: to)
    // unsetMirror(B) → setOrigin(B, 200, 0) → setMirror(A, C)
    // (no setMode: both A and B have the same mode in from and to)
    #expect(plan.ops == [
        .unsetMirror(DisplayUUID("B")),
        .setOrigin(DisplayUUID("B"), Point(x: 200, y: 0)),
        .setMirror(DisplayUUID("A"), of: DisplayUUID("C")),
    ])
}
