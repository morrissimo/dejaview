// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

private func display(_ id: String, x: Int = 0, main: Bool = false) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 100, height: 100, refreshHz: 60, scale: 1),
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: main)
}

private func profile(_ name: String, displays: [Display]) -> Profile {
    Profile(name: name, fingerprint: Fingerprint(displays: displays),
            arrangement: Arrangement(from: displays))
}

@Test func noProfileMatchesReturnsNoMatch() {
    let current = CurrentState(displays: [display("A"), display("B")])
    let other = profile("solo", displays: [display("A")])
    #expect(DecisionEngine.decide(current: current, profiles: [other]) == .noMatch)
}

@Test func matchingProfileWithSameLayoutReturnsAlreadyCorrect() {
    let displays = [display("A", main: true), display("B", x: 100)]
    let current = CurrentState(displays: displays)
    let p = profile("desk", displays: displays)
    #expect(DecisionEngine.decide(current: current, profiles: [p]) == .alreadyCorrect(profileName: "desk"))
}

@Test func matchingProfileWithDifferentLayoutReturnsApply() {
    let current = CurrentState(displays: [display("A", x: 0), display("B", x: 100)])
    let target = [display("A", x: 0), display("B", x: 999)]
    let p = profile("desk", displays: target)
    let decision = DecisionEngine.decide(current: current, profiles: [p])
    #expect(decision == .apply(profileName: "desk",
                               Plan(ops: [.setOrigin(DisplayUUID("B"), Point(x: 999, y: 0))])))
}

@Test func firstMatchingProfileWins() {
    let displays = [display("A")]
    let current = CurrentState(displays: displays)
    let p1 = profile("first", displays: displays)
    let p2 = profile("second", displays: displays)
    #expect(DecisionEngine.decide(current: current, profiles: [p1, p2]) == .alreadyCorrect(profileName: "first"))
}

// MARK: - Panel identity (design items 1, 2, 3, 9)

private let twin = DisplayModelID(vendor: 23139, product: 15914)
private let builtinModel = DisplayModelID(vendor: 1552, product: 41_234)
private let fhd = DisplayMode(width: 1920, height: 1080, refreshHz: 60, scale: 1)
private let s158 = "SN0158"
private let s165 = "SN0165"

private func d(uuid: String, serial: String?, x: Int, main: Bool = false,
               model: DisplayModelID? = twin, builtin: Bool = false) -> Display {
    Display(uuid: DisplayUUID(uuid), isBuiltin: builtin, mode: fhd,
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: main,
            model: model, serial: serial)
}

/// A saved profile captured from `displays` (panels come from the displays' serials).
private func saved(_ name: String, _ displays: [Display]) -> Profile {
    Profile(name: name, fingerprint: Fingerprint(displays: displays),
            arrangement: Arrangement(from: displays))
}

/// The home-desk profile with panels: …158 at (0,0) main, …165 at (1920,0).
private func homeDesk(serials: Bool = true) -> Profile {
    saved("home-desk", [
        d(uuid: "U1", serial: serials ? s158 : nil, x: 0, main: true),
        d(uuid: "U2", serial: serials ? s165 : nil, x: 1920),
    ])
}

@Test func swappedPanelsProduceApply() {
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: s165, x: 0, main: true),
        d(uuid: "U2", serial: s158, x: 1920),
    ])
    #expect(DecisionEngine.decide(current: current, profiles: [homeDesk()]) ==
            .apply(profileName: "home-desk",
                   Plan(ops: [.setOrigin(DisplayUUID("U1"), Point(x: 1920, y: 0)),
                              .setMain(DisplayUUID("U2"))])))
}

@Test func correctPanelsAreAlreadyCorrect() {
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: s158, x: 0, main: true),
        d(uuid: "U2", serial: s165, x: 1920),
    ])
    #expect(DecisionEngine.decide(current: current, profiles: [homeDesk()]) ==
            .alreadyCorrect(profileName: "home-desk"))
}

@Test func panelProfileMatchesWhenCGUUIDsChange() {
    let current = CurrentState(displays: [
        d(uuid: "X1", serial: s165, x: 0, main: true),
        d(uuid: "X2", serial: s158, x: 1920),
    ])
    #expect(ProfileMatcher.matches(homeDesk(), current))
    #expect(DecisionEngine.decide(current: current, profiles: [homeDesk()]) ==
            .apply(profileName: "home-desk",
                   Plan(ops: [.setOrigin(DisplayUUID("X1"), Point(x: 1920, y: 0)),
                              .setMain(DisplayUUID("X2"))])))
}

@Test(arguments: [false, true])
func legacyProfileOnSameModelPanelsNeedsResave(swapped: Bool) {
    let legacy = homeDesk(serials: false)
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: swapped ? s165 : s158, x: 0, main: true),
        d(uuid: "U2", serial: swapped ? s158 : s165, x: 1920),
    ])
    #expect(ProfileMatcher.matches(legacy, current))
    #expect(ProfileMatcher.uuidBoundCount(legacy, current) == 2)
    #expect(ProfileMatcher.ambiguousCount(legacy, current) == 2)
    #expect(DecisionEngine.decide(current: current, profiles: [legacy]) ==
            .needsResave(profileName: "home-desk"))
}

@Test func legacyProfileWithUniqueModelsStillMatches() {
    let legacy = saved("laptop", [
        d(uuid: "B", serial: nil, x: 0, main: true, model: builtinModel, builtin: true),
        d(uuid: "E", serial: nil, x: 1920),
    ])
    let current = CurrentState(displays: [
        d(uuid: "B", serial: nil, x: 0, main: true, model: builtinModel, builtin: true),
        d(uuid: "E", serial: s158, x: 1920),
    ])
    #expect(ProfileMatcher.uuidBoundCount(legacy, current) == 1)
    #expect(ProfileMatcher.ambiguousCount(legacy, current) == 0)
    #expect(DecisionEngine.decide(current: current, profiles: [legacy]) ==
            .alreadyCorrect(profileName: "laptop"))

    let moved = CurrentState(displays: [
        d(uuid: "B", serial: nil, x: 0, main: true, model: builtinModel, builtin: true),
        d(uuid: "E", serial: s158, x: 2560),
    ])
    #expect(DecisionEngine.decide(current: moved, profiles: [legacy]) ==
            .apply(profileName: "laptop",
                   Plan(ops: [.setOrigin(DisplayUUID("E"), Point(x: 1920, y: 0))])))
}

@Test func legacyProfileOnTwinsWithoutSerialsStillMatches() {
    let legacy = homeDesk(serials: false)
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: nil, x: 0, main: true),
        d(uuid: "U2", serial: nil, x: 1920),
    ])
    #expect(ProfileMatcher.uuidBoundCount(legacy, current) == 0)
    #expect(ProfileMatcher.ambiguousCount(legacy, current) == 0)
    #expect(DecisionEngine.decide(current: current, profiles: [legacy]) ==
            .alreadyCorrect(profileName: "home-desk"))
}

@Test func refusedProfileIsSkippedForCleanMatch() {
    let refused = saved("old", [
        d(uuid: "U1", serial: nil, x: 0, main: true),
        d(uuid: "U2", serial: nil, x: 1920),
    ])
    let clean = homeDesk()
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: s165, x: 0, main: true),
        d(uuid: "U2", serial: s158, x: 1920),
    ])
    #expect(ProfileMatcher.ambiguousCount(refused, current) == 2)
    #expect(DecisionEngine.decide(current: current, profiles: [refused, clean]) ==
            .apply(profileName: "home-desk",
                   Plan(ops: [.setOrigin(DisplayUUID("U1"), Point(x: 1920, y: 0)),
                              .setMain(DisplayUUID("U2"))])))
}

@Test func needsResaveNamesFirstRefusedWhenNothingElseMatches() {
    let first = saved("first", [
        d(uuid: "U1", serial: nil, x: 0, main: true),
        d(uuid: "U2", serial: nil, x: 1920),
    ])
    let second = saved("second", [
        d(uuid: "U1", serial: nil, x: 1920),
        d(uuid: "U2", serial: nil, x: 0, main: true),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: s158, x: 0, main: true),
        d(uuid: "U2", serial: s165, x: 1920),
    ])
    #expect(DecisionEngine.decide(current: current, profiles: [first, second]) ==
            .needsResave(profileName: "first"))
}

@Test func panelEntryDoesNotFallBackToUUID() {
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: nil, x: 0, main: true),
        d(uuid: "U2", serial: nil, x: 1920),
    ])
    #expect(!ProfileMatcher.matches(homeDesk(), current))
    #expect(DecisionEngine.decide(current: current, profiles: [homeDesk()]) == .noMatch)
}

@Test func mixedProfileBindsBuiltinByUUIDAndExternalsByPanel() {
    let p = saved("mixed", [
        d(uuid: "B", serial: nil, x: 0, main: true, model: builtinModel, builtin: true),
        d(uuid: "U1", serial: s158, x: 1512),
        d(uuid: "U2", serial: s165, x: 3432),
    ])
    let current = CurrentState(displays: [
        d(uuid: "B", serial: nil, x: 0, main: true, model: builtinModel, builtin: true),
        d(uuid: "U1", serial: s165, x: 1512),
        d(uuid: "U2", serial: s158, x: 3432),
    ])
    #expect(ProfileMatcher.uuidBoundCount(p, current) == 0)
    #expect(ProfileMatcher.ambiguousCount(p, current) == 0)
    #expect(DecisionEngine.decide(current: current, profiles: [p]) ==
            .apply(profileName: "mixed",
                   Plan(ops: [.setOrigin(DisplayUUID("U1"), Point(x: 3432, y: 0)),
                              .setOrigin(DisplayUUID("U2"), Point(x: 1512, y: 0))])))
}

@Test func twoEntriesCannotBindTheSameLiveDisplay() {
    let p = saved("dup", [
        d(uuid: "U1", serial: s158, x: 0, main: true),
        d(uuid: "U2", serial: s158, x: 1920),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: s158, x: 0, main: true),
        d(uuid: "U2", serial: s165, x: 1920),
    ])
    #expect(DecisionEngine.decide(current: current, profiles: [p]) == .noMatch)
}

@Test func extraOrMissingLiveDisplayIsNoMatch() {
    let extra = CurrentState(displays: [
        d(uuid: "U1", serial: s158, x: 0, main: true),
        d(uuid: "U2", serial: s165, x: 1920),
        d(uuid: "U3", serial: "SN0999", x: 3840),
    ])
    let missing = CurrentState(displays: [
        d(uuid: "U1", serial: s158, x: 0, main: true),
    ])
    #expect(DecisionEngine.decide(current: extra, profiles: [homeDesk()]) == .noMatch)
    #expect(DecisionEngine.decide(current: missing, profiles: [homeDesk()]) == .noMatch)
}

@Test func swappedPanelsWithMirrorProducePlan() {
    // Saved: …158 (U1) main, …165 (U2) mirrors it. Live: the panels swapped engines.
    let savedProfile = Profile(
        name: "mirrored",
        fingerprint: Fingerprint(Set([DisplayUUID("U1"), DisplayUUID("U2")])),
        arrangement: Arrangement(displays: [
            DisplayState(uuid: DisplayUUID("U1"), mode: fhd, origin: Point(x: 0, y: 0),
                         mirrorOf: nil, isMain: true,
                         panel: PanelID(vendor: twin.vendor, product: twin.product, serial: s158)),
            DisplayState(uuid: DisplayUUID("U2"), mode: fhd, origin: Point(x: 0, y: 0),
                         mirrorOf: DisplayUUID("U1"), isMain: false,
                         panel: PanelID(vendor: twin.vendor, product: twin.product, serial: s165)),
        ]))
    // Live: the roles are inverted — …158's display (U2) mirrors …165's display (U1), which is main.
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: s165, x: 0, main: true),
        Display(uuid: DisplayUUID("U2"), isBuiltin: false, mode: fhd, origin: Point(x: 0, y: 0),
                mirrorOf: DisplayUUID("U1"), isMain: false, model: twin, serial: s158),
    ])
    // Result: …165's display (U1) mirrors …158's display (U2), and U2 is main.
    #expect(DecisionEngine.decide(current: current, profiles: [savedProfile]) ==
            .apply(profileName: "mirrored",
                   Plan(ops: [.unsetMirror(DisplayUUID("U2")),
                              .setMirror(DisplayUUID("U1"), of: DisplayUUID("U2")),
                              .setMain(DisplayUUID("U2"))])))
}
