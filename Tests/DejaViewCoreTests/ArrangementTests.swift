// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func display(_ id: String, main: Bool = false, x: Int = 0) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 100, height: 100, refreshHz: 60, scale: 1),
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: main)
}

@Test func arrangementSortsDisplaysByUUID() {
    let arr = Arrangement(from: [display("B"), display("A")])
    #expect(arr.displays.map(\.uuid.rawValue) == ["A", "B"])
}

@Test func arrangementEqualityIsOrderIndependentOfInput() {
    let a = Arrangement(from: [display("A", x: 0), display("B", x: 100)])
    let b = Arrangement(from: [display("B", x: 100), display("A", x: 0)])
    #expect(a == b)
}

@Test func arrangementDropsIsBuiltinButKeepsConfigurableState() {
    let arr = Arrangement(from: [display("A", main: true, x: 50)])
    let state = arr.displays[0]
    #expect(state.uuid == DisplayUUID("A"))
    #expect(state.origin == Point(x: 50, y: 0))
    #expect(state.isMain == true)
}

@Test func currentStateDerivesFingerprintAndArrangement() {
    let state = CurrentState(displays: [display("A"), display("B")])
    #expect(state.fingerprint == Fingerprint(Set([DisplayUUID("A"), DisplayUUID("B")])))
    #expect(state.arrangement.displays.count == 2)
}

@Test func arrangementCodableRoundTrips() throws {
    let a = Arrangement(from: [display("A", main: true), display("B", x: 100)])
    let data = try JSONEncoder().encode(a)
    let decoded = try JSONDecoder().decode(Arrangement.self, from: data)
    #expect(decoded == a)
}
