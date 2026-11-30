// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func panelDisplay(_ id: String, model: DisplayModelID? = nil, serial: String? = nil) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 1920, height: 1080, refreshHz: 100, scale: 1),
            origin: Point(x: 0, y: 0), mirrorOf: nil, isMain: true,
            model: model, serial: serial)
}

@Test func panelIsNilWithoutSerialOrModel() {
    let model = DisplayModelID(vendor: 1, product: 2)
    #expect(panelDisplay("A", model: model, serial: nil).panel == nil)
    #expect(panelDisplay("A", model: nil, serial: "S1").panel == nil)
}

@Test func panelCombinesModelAndSerial() {
    let d = panelDisplay("A", model: DisplayModelID(vendor: 1, product: 2), serial: "S1")
    #expect(d.panel == PanelID(vendor: 1, product: 2, serial: "S1"))
}

@Test func displayStateCopiesPanelFromDisplay() {
    let d = panelDisplay("A", model: DisplayModelID(vendor: 1, product: 2), serial: "S1")
    let arr = Arrangement(from: [d])
    #expect(arr.displays[0].panel == PanelID(vendor: 1, product: 2, serial: "S1"))
}

@Test func legacyProfileJSONDecodesWithNilPanel() throws {
    let json = #"[{"name":"desk","fingerprint":{"uuids":[{"rawValue":"U1"}]},"arrangement":{"displays":[{"uuid":{"rawValue":"U1"},"mode":{"width":1920,"height":1080,"refreshHz":100,"scale":1},"origin":{"x":0,"y":0},"isMain":true}]}}]"#
    let profiles = try JSONDecoder().decode([Profile].self, from: Data(json.utf8))
    #expect(profiles[0].arrangement.displays[0].panel == nil)
    #expect(profiles[0].arrangement.displays[0].uuid == DisplayUUID("U1"))
}

private func panelProfile() -> Profile {
    let d = panelDisplay("U1", model: DisplayModelID(vendor: 1, product: 2), serial: "S1")
    return Profile(name: "desk", fingerprint: Fingerprint(displays: [d]),
                   arrangement: Arrangement(from: [d]))
}

@Test func profileWithPanelRoundTrips() throws {
    let p = panelProfile()
    let decoded = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
    #expect(decoded == p)
    #expect(decoded.arrangement.displays[0].panel == PanelID(vendor: 1, product: 2, serial: "S1"))
}

@Test func encodedProfileKeepsLegacyUUIDKeys() throws {
    let data = try JSONEncoder().encode(panelProfile())
    let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let arr = try #require(obj["arrangement"] as? [String: Any])
    let displays = try #require(arr["displays"] as? [[String: Any]])
    let uuid = try #require(displays[0]["uuid"] as? [String: Any])
    #expect(uuid["rawValue"] as? String == "U1")
    let fp = try #require(obj["fingerprint"] as? [String: Any])
    let uuids = try #require(fp["uuids"] as? [[String: Any]])
    #expect(uuids.first?["rawValue"] as? String == "U1")
}
