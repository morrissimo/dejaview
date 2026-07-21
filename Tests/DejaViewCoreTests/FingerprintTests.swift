// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func display(_ id: String) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 100, height: 100, refreshHz: 60, scale: 1),
            origin: Point(x: 0, y: 0), mirrorOf: nil, isMain: false)
}

@Test func fingerprintEqualsRegardlessOfOrder() {
    let a = Fingerprint(displays: [display("A"), display("B")])
    let b = Fingerprint(displays: [display("B"), display("A")])
    #expect(a == b)
}

@Test func fingerprintDiffersWhenDisplaySetDiffers() {
    let a = Fingerprint(displays: [display("A"), display("B")])
    let c = Fingerprint(displays: [display("A")])
    #expect(a != c)
}

@Test func fingerprintExposesUUIDSet() {
    let a = Fingerprint(displays: [display("A"), display("B")])
    #expect(a.uuids == Set([DisplayUUID("A"), DisplayUUID("B")]))
}

@Test func fingerprintCodableRoundTrips() throws {
    let a = Fingerprint(Set([DisplayUUID("A"), DisplayUUID("B")]))
    let data = try JSONEncoder().encode(a)
    let decoded = try JSONDecoder().decode(Fingerprint.self, from: data)
    #expect(decoded == a)
}
