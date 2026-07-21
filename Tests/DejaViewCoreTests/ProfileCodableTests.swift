// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func sampleArrangement() -> Arrangement {
    Arrangement(from: [
        Display(uuid: DisplayUUID("A"), isBuiltin: true,
                mode: DisplayMode(width: 1728, height: 1117, refreshHz: 60, scale: 2),
                origin: Point(x: 0, y: 0), mirrorOf: nil, isMain: true),
        Display(uuid: DisplayUUID("B"), isBuiltin: false,
                mode: DisplayMode(width: 2560, height: 1440, refreshHz: 60, scale: 1),
                origin: Point(x: 1728, y: 0), mirrorOf: nil, isMain: false),
    ])
}

@Test func profileCodableRoundTrips() throws {
    let p = Profile(name: "desk",
                    fingerprint: Fingerprint(Set([DisplayUUID("A"), DisplayUUID("B")])),
                    arrangement: sampleArrangement())
    let data = try JSONEncoder().encode(p)
    let decoded = try JSONDecoder().decode(Profile.self, from: data)
    #expect(decoded == p)
}

@Test func profileArrayCodableRoundTrips() throws {
    let p = Profile(name: "desk",
                    fingerprint: Fingerprint(Set([DisplayUUID("A")])),
                    arrangement: Arrangement(displays: []))
    let data = try JSONEncoder().encode([p])
    let decoded = try JSONDecoder().decode([Profile].self, from: data)
    #expect(decoded == [p])
}
