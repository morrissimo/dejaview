// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func tempURL() -> URL {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("dejaview-tests-\(UUID().uuidString)", isDirectory: true)
    return dir.appendingPathComponent("profiles.json")
}

private func sampleProfile(_ name: String) -> Profile {
    Profile(name: name, fingerprint: Fingerprint(Set([DisplayUUID("A")])),
            arrangement: Arrangement(displays: []))
}

@Test func loadingMissingFileReturnsEmpty() throws {
    let store = JSONProfileStore(url: tempURL())
    #expect(try store.load().isEmpty)
}

@Test func savedProfilesReloadEqual() throws {
    let url = tempURL()
    let store = JSONProfileStore(url: url)
    let profiles = [sampleProfile("desk"), sampleProfile("solo")]
    try store.save(profiles)
    let reloaded = try JSONProfileStore(url: url).load()
    #expect(reloaded == profiles)
}

@Test func saveCreatesParentDirectories() throws {
    let url = tempURL()  // parent dir does not exist yet
    let store = JSONProfileStore(url: url)
    try store.save([sampleProfile("desk")])
    #expect(FileManager.default.fileExists(atPath: url.path))
}
