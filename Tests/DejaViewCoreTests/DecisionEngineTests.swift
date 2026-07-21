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
