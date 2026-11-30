// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
import DejaViewCore
@testable import DejaViewSystem

private let hwTestCondition: ConditionTrait = .enabled(
    if: ProcessInfo.processInfo.environment["DEJAVIEW_HW_TEST"] == "1",
    "set DEJAVIEW_HW_TEST=1 to run hardware tests"
)

@Test(hwTestCondition) func readerReturnsAtLeastOneDisplay() throws {
    let state = try QuartzDisplayReader().currentState()
    #expect(!state.displays.isEmpty)
    #expect(state.displays.contains { $0.isMain })
}

@Test(hwTestCondition) func readerProducesStableUUIDs() throws {
    let a = try QuartzDisplayReader().currentState()
    let b = try QuartzDisplayReader().currentState()
    #expect(a.fingerprint == b.fingerprint)  // UUIDs stable across reads
}

/// Confirms that when a hardware mirror is present, the reader sees it and its master.
/// Skips (not fails) when DEJAVIEW_HW_TEST is unset or when no mirrored display is attached.
@Test(hwTestCondition) func readerIncludesMirroredDisplayWhenPresent() throws {
    let state = try QuartzDisplayReader().currentState()
    let mirrored = state.displays.filter { $0.mirrorOf != nil }
    guard !mirrored.isEmpty else {
        // No mirror present in the current hardware setup — skip gracefully.
        return
    }
    let allUUIDs = Set(state.displays.map { $0.uuid })
    for panel in mirrored {
        // mirrorOf is guaranteed non-nil by the filter above
        let masterUUID = panel.mirrorOf!
        #expect(allUUIDs.contains(masterUUID),
                "mirrored panel \(panel.uuid) points at master \(masterUUID) which must also appear in the display list")
    }
}

/// Two reads must yield the same uuid → serial map.
/// Passes vacuously (returns early) when no attached display has a readable serial,
/// e.g. a built-in panel alone; attach an external serial-bearing panel to exercise it.
@Test(hwTestCondition) func readerSerialsAreStableAcrossReads() throws {
    let a = try QuartzDisplayReader().currentState()
    guard a.displays.contains(where: { $0.serial != nil }) else { return }
    let b = try QuartzDisplayReader().currentState()
    let mapA = Dictionary(a.displays.map { ($0.uuid, $0.serial) }, uniquingKeysWith: { x, _ in x })
    let mapB = Dictionary(b.displays.map { ($0.uuid, $0.serial) }, uniquingKeysWith: { x, _ in x })
    // Compare to a Bool first so a failure does not expand the maps (and serials) into the output.
    let stable = mapA == mapB
    #expect(stable, "uuid → serial map changed between reads")
}

/// Two attached displays of the same model must each get a distinct panel key.
/// Passes vacuously (returns early) when no two attached displays share a model;
/// attach two same-model external serial-bearing panels to exercise it.
@Test(hwTestCondition) func sameModelPanelsGetDistinctPanelKeys() throws {
    let state = try QuartzDisplayReader().currentState()
    var groups: [DisplayModelID: [Display]] = [:]
    for d in state.displays {
        if let model = d.model { groups[model, default: []].append(d) }
    }
    let shared = groups.values.filter { $0.count >= 2 }
    guard !shared.isEmpty else { return }
    for group in shared {
        let panels = group.map(\.panel)
        // Reduce to Bools before #expect so a failure never expands panel keys (serials)
        // into the output; messages name UUIDs only.
        let allKeyed = panels.allSatisfy { $0 != nil }
        let distinct = Set(panels.compactMap { $0 }).count == group.count
        #expect(allKeyed, "every same-model display needs a panel key: \(group.map(\.uuid))")
        #expect(distinct, "panel keys must be distinct for \(group.map(\.uuid))")
    }
}

@Test(hwTestCondition) func panelIdentityIsAvailableOnThisMac() throws {
    let state = try QuartzDisplayReader().currentState()
    #expect(state.panelIdentityUnavailable == false)
    #expect(PanelIdentityReader.symbolAvailable)
}
