// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import DejaViewCore
import DejaViewTestSupport

private func display(_ id: String, x: Int) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 100, height: 100, refreshHz: 60, scale: 1),
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: false)
}

@Test func settledWithMatchingDifferentLayoutApplies() throws {
    // current has B at x=0; profile wants B at x=500
    let current = CurrentState(displays: [display("A", x: 0), display("B", x: 0)])
    let target = [display("A", x: 0), display("B", x: 500)]
    let profile = Profile(name: "desk", fingerprint: Fingerprint(displays: target),
                          arrangement: Arrangement(from: target))
    let reader = FakeReader([current])
    let applier = RecordingApplier()
    let daemon = Daemon(reader: reader, applier: applier, store: FakeStore([profile]))

    daemon.handleSettled()

    #expect(applier.applied == [Plan(ops: [.setOrigin(DisplayUUID("B"), Point(x: 500, y: 0))])])
}

@Test func settledWithAlreadyCorrectLayoutDoesNotApply() {
    let displays = [display("A", x: 0), display("B", x: 500)]
    let profile = Profile(name: "desk", fingerprint: Fingerprint(displays: displays),
                          arrangement: Arrangement(from: displays))
    let applier = RecordingApplier()
    let daemon = Daemon(reader: FakeReader([CurrentState(displays: displays)]),
                        applier: applier, store: FakeStore([profile]))

    daemon.handleSettled()

    #expect(applier.applied.isEmpty)
}

@Test func settledWithNoMatchingProfileDoesNotApply() {
    let applier = RecordingApplier()
    let daemon = Daemon(reader: FakeReader([CurrentState(displays: [display("A", x: 0)])]),
                        applier: applier, store: FakeStore([]))
    daemon.handleSettled()
    #expect(applier.applied.isEmpty)
}

@Test func settledWithDuplicateDisplayIdentitiesLogsWarning() {
    // Two panels resolve to the same UUID (byte-identical EDIDs, the degenerate case).
    let dup = CurrentState(displays: [display("A", x: 0), display("DUP", x: 0), display("DUP", x: 100)])
    var logs: [String] = []
    let daemon = Daemon(reader: FakeReader([dup]), applier: RecordingApplier(),
                        store: FakeStore([]), log: { logs.append($0) })

    daemon.handleSettled()

    #expect(logs.contains { $0.contains("share the same identity") && $0.contains("DUP") })
}

@Test func reentrantSettleDuringApplyIsSuppressedToPreventLoop() {
    // Simulate the apply itself triggering another settle synchronously.
    let current = CurrentState(displays: [display("A", x: 0), display("B", x: 0)])
    let target = [display("A", x: 0), display("B", x: 500)]
    let profile = Profile(name: "desk", fingerprint: Fingerprint(displays: target),
                          arrangement: Arrangement(from: target))
    let applier = RecordingApplier()
    let daemon = Daemon(reader: FakeReader([current]),
                        applier: applier, store: FakeStore([profile]))
    applier.onApply = { daemon.handleSettled() }  // re-entrant call mid-apply

    daemon.handleSettled()

    // Exactly one apply — the re-entrant settle was suppressed.
    #expect(applier.applied.count == 1)
}
