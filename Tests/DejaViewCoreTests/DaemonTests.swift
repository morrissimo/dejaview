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

private let p4Model = DisplayModelID(vendor: 23139, product: 15914)
private let p4Mode = DisplayMode(width: 1920, height: 1080, refreshHz: 60, scale: 1)

private func p4Display(_ uuid: String, serial: String?, x: Int, main: Bool = false,
                        model: DisplayModelID? = p4Model) -> Display {
    Display(uuid: DisplayUUID(uuid), isBuiltin: false, mode: p4Mode,
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: main,
            model: model, serial: serial)
}

private func p4Profile(_ name: String, _ displays: [Display], legacy: Bool) -> Profile {
    let arr = Arrangement(from: displays)
    let states = legacy
        ? arr.displays.map { DisplayState(uuid: $0.uuid, mode: $0.mode, origin: $0.origin,
                                          mirrorOf: $0.mirrorOf, isMain: $0.isMain) }
        : arr.displays
    let arrangement = Arrangement(displays: states)
    return Profile(name: name, fingerprint: Fingerprint(Set(states.map(\.uuid))),
                   arrangement: arrangement)
}

@Test func daemonWarnsOnIndistinguishableModels() {
    let state = CurrentState(displays: [p4Display("A", serial: nil, x: 0, main: true),
                                        p4Display("B", serial: "S2", x: 1920)])
    var logs: [String] = []
    let daemon = Daemon(reader: FakeReader([state]), applier: RecordingApplier(),
                        store: FakeStore([]), log: { logs.append($0) })
    daemon.handleSettled()
    #expect(logs.contains("WARNING: 2 displays of the same model (vendor 23139, product 15914) cannot be told apart by serial — falling back to the CoreGraphics UUID, which may move between them. See docs/display-identity.md"))
}

@Test func daemonLogsPanelIdentityUnavailableOnlyOnce() {
    let state = CurrentState(displays: [p4Display("A", serial: nil, x: 0, main: true, model: nil)],
                             panelIdentityUnavailable: true)
    var logs: [String] = []
    let daemon = Daemon(reader: FakeReader([state]), applier: RecordingApplier(),
                        store: FakeStore([]), log: { logs.append($0) })
    daemon.handleSettled()
    daemon.handleSettled()
    let line = "WARNING: panel serials are unavailable on this system — identifying displays by CoreGraphics UUID only"
    #expect(logs.filter { $0 == line }.count == 1)
}

@Test func daemonHintsLegacyProfileOncePerName() {
    let live = [p4Display("A", serial: "S1", x: 0, main: true)]
    let profile = p4Profile("solo", live, legacy: true)
    var logs: [String] = []
    let daemon = Daemon(reader: FakeReader([CurrentState(displays: live)]),
                        applier: RecordingApplier(), store: FakeStore([profile]),
                        log: { logs.append($0) })
    daemon.handleSettled()
    daemon.handleSettled()
    let line = "profile 'solo' identifies 1 display(s) by CoreGraphics UUID although a panel serial is available — re-save it while the layout is physically correct (docs/display-identity.md#migrating-a-profile)"
    #expect(logs.filter { $0 == line }.count == 1)
}

@Test func daemonDoesNotHintForPanelProfile() {
    let live = [p4Display("A", serial: "S1", x: 0, main: true)]
    let profile = p4Profile("solo", live, legacy: false)
    var logs: [String] = []
    let daemon = Daemon(reader: FakeReader([CurrentState(displays: live)]),
                        applier: RecordingApplier(), store: FakeStore([profile]),
                        log: { logs.append($0) })
    daemon.handleSettled()
    #expect(logs.contains("layout already matches profile 'solo'"))
    #expect(!logs.contains { $0.contains("by CoreGraphics UUID although") })
}

@Test func daemonRefusesAmbiguousLegacyProfileWithoutApplying() {
    let live = [p4Display("U1", serial: "158", x: 0, main: true),
                p4Display("U2", serial: "165", x: 1920)]
    // Same UUIDs, legacy entries, but saved with a different layout so an apply would be needed.
    let saved = [p4Display("U1", serial: "158", x: 0, main: true),
                 p4Display("U2", serial: "165", x: 3840)]
    let profile = p4Profile("desk", saved, legacy: true)
    var logs: [String] = []
    let applier = RecordingApplier()
    let daemon = Daemon(reader: FakeReader([CurrentState(displays: live)]),
                        applier: applier, store: FakeStore([profile]),
                        log: { logs.append($0) })
    daemon.handleSettled()
    #expect(applier.applied.isEmpty)
    #expect(logs.contains { $0.contains("profile 'desk' was saved before panel serials") })
}

@Test func daemonExplainsPanelProfileWithUnreadableSerials() {
    let saved = [p4Display("U1", serial: "158", x: 0, main: true),
                 p4Display("U2", serial: "165", x: 1920)]
    let live = [p4Display("U1", serial: nil, x: 0, main: true),
                p4Display("U2", serial: nil, x: 1920)]
    var logs: [String] = []
    let daemon = Daemon(reader: FakeReader([CurrentState(displays: live)]),
                        applier: RecordingApplier(),
                        store: FakeStore([p4Profile("desk", saved, legacy: false)]),
                        log: { logs.append($0) })
    daemon.handleSettled()
    #expect(logs.contains("no profile matches current displays"))
    #expect(logs.contains("profile 'desk' has the connected displays' CoreGraphics UUIDs, but its panel serials do not match what was read (or none could be read) — not applying it"))
}
