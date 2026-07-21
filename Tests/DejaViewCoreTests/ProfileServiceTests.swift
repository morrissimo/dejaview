// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

private func display(_ id: String, x: Int = 0) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 100, height: 100, refreshHz: 60, scale: 1),
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: false)
}

@Test func makeProfileCapturesFingerprintAndArrangement() {
    let state = CurrentState(displays: [display("A"), display("B", x: 100)])
    let p = ProfileService.makeProfile(name: "desk", from: state)
    #expect(p.name == "desk")
    #expect(p.fingerprint == Fingerprint(Set([DisplayUUID("A"), DisplayUUID("B")])))
    #expect(p.arrangement == state.arrangement)
}

@Test func upsertAppendsNewProfile() {
    let a = ProfileService.makeProfile(name: "a", from: CurrentState(displays: [display("A")]))
    let b = ProfileService.makeProfile(name: "b", from: CurrentState(displays: [display("B")]))
    let result = ProfileService.upsert(b, into: [a])
    #expect(result.map(\.name) == ["a", "b"])
}

@Test func upsertReplacesSameNameInPlace() {
    let v1 = ProfileService.makeProfile(name: "desk", from: CurrentState(displays: [display("A", x: 0)]))
    let v2 = ProfileService.makeProfile(name: "desk", from: CurrentState(displays: [display("A", x: 500)]))
    let result = ProfileService.upsert(v2, into: [v1])
    #expect(result.count == 1)
    #expect(result[0].arrangement == v2.arrangement)
}

@Test func removeDropsNamedProfile() {
    let a = ProfileService.makeProfile(name: "a", from: CurrentState(displays: [display("A")]))
    let b = ProfileService.makeProfile(name: "b", from: CurrentState(displays: [display("B")]))
    let result = ProfileService.remove(name: "a", from: [a, b])
    #expect(result.map(\.name) == ["b"])
}
